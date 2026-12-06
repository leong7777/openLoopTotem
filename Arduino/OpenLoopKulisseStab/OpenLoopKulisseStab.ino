// OpenLoopKulisseStab – Open Loop Totem: Stab-Erkennung (7 Plätze + Jetzt-Platz) + Bluetooth
// Stand 06.12.2026: STABLE_READS 3 → 6 (keine Fehlzuordnung beim Aufstecken), Gerätename „OpenLoopTotem“.
// Der alte Sketch „mit nfc/Arduino/OpenLoopKulisse“ bleibt unverändert.
//
// Bluetooth (gleicher Service wie bisher, die App sucht nach der Service-UUID, nicht nach dem Namen):
//   Service  6f4c0001-…
//   TAG      6f4c0002-…  Element im Jetzt-Platz: "E1"…"E7" oder "leer"
//   STAB     6f4c0003-…  alle 8 Plätze als Text, Reihenfolge P1,P2,…,P7,JETZT
//                        z. B. "E4,-,E1,-,-,-,-,E3"   (- = leer, ? = Kurzschluss/Kontaktfehler)
// Beide senden eine Meldung (notify), sobald sich etwas ändert.
//
// Serieller Monitor 115200 Baud. Testbefehle ohne Stab:
//   set 3 E5   -> Platz 3 = E5 (Platz 8 = Jetzt)      clr 3 -> Platz 3 leer
//   live       -> wieder echte Messung                 mv    -> aktuelle Messwerte anzeigen

#include "driver/gpio.h"
#include <BLE.h>          // esp32-Core 4.x: neue BLE-Bibliothek (ersetzt BLEDevice.h)

#define DEVICE_NAME   "OpenLoopTotem"
#define SERVICE_UUID  "6f4c0001-7a3e-4b8e-9d4f-0c1e5a7b2d10"
#define TAG_UUID      "6f4c0002-7a3e-4b8e-9d4f-0c1e5a7b2d10"
#define STAB_UUID     "6f4c0003-7a3e-4b8e-9d4f-0c1e5a7b2d10"

const int   PINS[8] = {32, 33, 25, 26, 27, 14, 13, 4};    // Platz 1–7, Jetzt-Platz
const char* NAME[8] = {"P1", "P2", "P3", "P4", "P5", "P6", "P7", "JETZT"};

// Grenzen in mV (gemessen 27./28.11., geprüft 06.12. mit Magnet-Pogo-Steckern: Werte mittig im Bereich)
// unter [0] = Kurzschluss, dann E1..E7, ab [7] = leer
const int GA[8] = {180, 330, 445, 645,  930, 1300, 1730, 2550};   // Platz 1–2 (D32, D33)
const int GB[8] = {300, 645, 895, 1275, 1725, 2250, 2720, 3050};  // Platz 3–Jetzt

// Welches Element gehört zu welchem Messbereich (Stand 05.12.2026):
// Bereich:   1     2     3     4    5     6     7
// Widerst.: 3,3k  4,7k  6,8k  10k  15k   22k   33k
// Element:   E1    E2    E3    E4   E6    E5    E7    <- 22k ist jetzt E5, 15k wird später E6
const int RANGE_TO_E[8] = {0, 1, 2, 3, 4, 6, 5, 7};

// So oft hintereinander gleich = gültig (je ca. 60 ms). 6 ≈ 0,4 s:
// ein halb eingerasteter Stecker wird so nicht als falsches Element gemeldet.
const int STABLE_READS = 6;

int stableCls[8], lastCls[8], cnt[8], lastMv[8];
bool simulate = false;

BLECharacteristic tagChar;    // in Core 4.x Werte statt Zeiger
BLECharacteristic stabChar;
bool bleConnected = false;

// ---------- Messen ----------
int readMv(int pin) {
  long s = 0;
  for (int k = 0; k < 16; k++) s += analogReadMilliVolts(pin);
  return s / 16;
}

int classify(int i, int mv) {           // -1 = Kurzschluss, 0 = leer, sonst Elementnummer E1..E7
  const int* g = (i < 2) ? GA : GB;
  if (mv < g[0]) return -1;
  for (int r = 1; r <= 7; r++) if (mv < g[r]) return RANGE_TO_E[r];
  return 0;
}

String clsText(int c) {
  if (c == 0)  return "-";
  if (c == -1) return "?";
  return "E" + String(c);
}

// ---------- Bluetooth ----------
// Verbinden/Trennen wird in setup() per Lambda behandelt (Core 4.x)

String stabText() {
  String s;
  for (int i = 0; i < 8; i++) { if (i) s += ","; s += clsText(stableCls[i]); }
  return s;
}

String jetztText() {
  int c = stableCls[7];
  return (c >= 1) ? clsText(c) : String("leer");
}

String lastJetzt = "";

void publish() {
  String st = stabText();
  stabChar.setValue(st);
  stabChar.notify();

  String j = jetztText();
  if (j != lastJetzt) {
    // wie im alten Sketch: bei Wechsel von einem Element zum anderen erst „leer“
    if (lastJetzt.length() && lastJetzt != "leer" && j != "leer") {
      String l = "leer";
      tagChar.setValue(l);
      tagChar.notify();
      delay(20);
    }
    tagChar.setValue(j);
    tagChar.notify();
    lastJetzt = j;
  }
  Serial.println("[STAB] " + st + "   [JETZT] " + j);
}

// ---------- Serielle Testbefehle ----------
void readSerial() {
  if (!Serial.available()) return;
  String line = Serial.readStringUntil('\n');
  line.trim();
  if (line.startsWith("set ") || line.startsWith("clr ")) {
    int p = line.substring(4, 5).toInt();
    if (p < 1 || p > 8) { Serial.println("Platz 1–8"); return; }
    simulate = true;
    int c = 0;
    if (line.startsWith("set ")) { int e = line.substring(line.indexOf('E') + 1).toInt(); c = (e >= 1 && e <= 7) ? e : 0; }
    stableCls[p - 1] = c;
    Serial.println("[SIM] Messung pausiert, „live“ schaltet zurück");
    publish();
  } else if (line == "live") {
    simulate = false;
    Serial.println("[LIVE] echte Messung");
  } else if (line == "mv") {
    for (int i = 0; i < 8; i++) Serial.printf("%s:%5d mV  ", NAME[i], readMv(PINS[i]));
    Serial.println();
  }
}

// ---------- Setup / Loop ----------
void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\nOpenLoopTotem – Stab-Erkennung + Bluetooth");

  analogReadResolution(12);
  analogSetAttenuation(ADC_11db);
  for (int i = 0; i < 8; i++) {
    analogRead(PINS[i]);                    // ADC einrichten
    gpio_pullup_en((gpio_num_t)PINS[i]);    // danach Pull-up an
    gpio_pulldown_dis((gpio_num_t)PINS[i]);
    stableCls[i] = lastCls[i] = 0; cnt[i] = 0;
  }

  BLE.begin(DEVICE_NAME);
  BLEServer server = BLE.createServer();
  server.onConnect([](BLEServer &srv, const BLEConnInfo &conn) {
    bleConnected = true;
    Serial.println("[BLE] iPhone verbunden");
  });
  server.onDisconnect([](BLEServer &srv, const BLEConnInfo &conn, uint8_t reason) {
    bleConnected = false;
    Serial.println("[BLE] getrennt, werbe wieder");
  });
  server.advertiseOnDisconnect(true);     // wirbt nach Trennen automatisch wieder

  static const BLEUUID SVC_UUID(SERVICE_UUID);
  static const BLEUUID TAG_CHR(TAG_UUID);
  static const BLEUUID STAB_CHR(STAB_UUID);
  BLEService service = server.createService(SVC_UUID);
  tagChar  = service.createCharacteristic(TAG_CHR,
      BLEProperty::Read | BLEProperty::Notify, BLEPermission::ReadOpen);   // CCCD kommt automatisch
  stabChar = service.createCharacteristic(STAB_CHR,
      BLEProperty::Read | BLEProperty::Notify, BLEPermission::ReadOpen);
  tagChar.setValue("leer");
  stabChar.setValue("-,-,-,-,-,-,-,-");
  server.start();                         // GATT-Datenbank festschreiben (neu in Core 4.x)

  BLE.getAdvertising().addServiceUUID(SVC_UUID);
  BLE.startAdvertising();
  Serial.println("[BLE] wirbt als " DEVICE_NAME);

  publish();
}

void loop() {
  readSerial();
  if (!simulate) {
    bool changed = false;
    for (int i = 0; i < 8; i++) {
      int mv = readMv(PINS[i]);
      int c = classify(i, mv);
      if (c == lastCls[i]) cnt[i]++; else { lastCls[i] = c; cnt[i] = 1; }
      if (cnt[i] >= STABLE_READS && c != stableCls[i]) {
        stableCls[i] = c; lastMv[i] = mv; changed = true;
        Serial.printf("[%s -> %s, %d mV]\n", NAME[i], clsText(c).c_str(), mv);
      }
    }
    if (changed) publish();
  }
  delay(50);
}
