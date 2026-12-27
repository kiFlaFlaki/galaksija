// ============================================================
// galaksija_term.h - nacin rada TERM2 za BBS2.gtp
//
// Galaksija uvijek pita, Wemos odgovara tocno jednom:
//   FF D7 tip br duljina podaci[duljina] s1 s2
// Ponovljen "br" = ponovljen odgovor iz spremnika, bez ponovnog
// izvrsavanja. Kad ima novosti, Wemos "zvoni" nizom nula.
//
// Upiti: I info, L n stavka imenika, K n spoji stavku, C host:port,
//        P upit, S tekst, H prekid veze, Q kraj (natrag u PROTO)
//        G n brzi tekst za ekran, V n [unos] posalji unos + brzi tekst
// ============================================================
#pragma once

static const uint8_t  TERM_CHUNK      = 64;    // najvise teksta po odgovoru
static const uint8_t  TERM_MAXREQ     = 66;
static const uint16_t TERM_RING_MS    = 30;    // dulje od jedne slike (20 ms)
static const uint16_t TERM_RING_GAP   = 250;
static const char*    TERM_DIR_FILE   = "/bbs.cfg";
static const char*    TERM_OPT_FILE   = "/term.cfg";
static const char*    TERM_WIFI_FILE  = "/wifi.cfg";
static const char*    TERM_DIR_DEFAULT =
  "RETROCAMPUS|bbs.retrocampus.com|6561\n"
  "PHII (S. BOLTON)|bbs.sydbolton.ca|6502\n"
  "CAPTAINS QUARTERS|cqbbs.ddns.net|6502\n"
  "SINCLAIR BBS|bbs.outsoftware.it|21422\n";

enum TermState : uint8_t { TS_OFF = 0, TS_DIALING = 1, TS_ONLINE = 2, TS_FAILED = 3 };

// 0 = CR LF, 1 = CR, 2 = LF
uint8_t termEnter = 0;
// 1 = u Galaksiji 2024 je EPROM s malim slovima (font/)
bool termLower = false;

// ---------- red cekanja prema Galaksiji ----------
static const uint16_t TQ_SZ = 1024;
static uint8_t  tq[TQ_SZ];
static uint16_t tqHead = 0, tqTail = 0;
static uint16_t tqCount() { return (uint16_t)((tqHead + TQ_SZ - tqTail) % TQ_SZ); }
static uint16_t tqFree()  { return (uint16_t)(TQ_SZ - 1 - tqCount()); }
// Kraj reda: CR, LF, CR LF, LF CR, CR 0 LF i CR CR LF svi su jedan novi red.
static uint8_t nlSt = 0;              // 1 = zadnji je bio CR, 2 = sam LF
static uint8_t nlPend = 0;            // CR iza CR: prazan red, osim ako stigne LF
static bool    nlText = false;        // u ovom redu vec nesto pise
static void tqPut(uint8_t b);
static void nlFlush() {
  uint8_t n = nlPend;
  nlPend = 0;
  while (n--) tqPut(13);
}
static void tqPut(uint8_t b) {
  if (b == 13) nlText = false;
  else {
    if (nlPend) nlFlush();
    nlSt = 0;
    nlText = b >= 0x20;
  }
  uint16_t n = (uint16_t)((tqHead + 1) % TQ_SZ);
  if (n == tqTail) return;            // ne dogadja se: citamo samo dok ima mjesta
  tq[tqHead] = b; tqHead = n;
}
static uint8_t tqGet() {
  uint8_t b = tq[tqTail];
  tqTail = (uint16_t)((tqTail + 1) % TQ_SZ);
  return b;
}

// ---------- stanje ----------
static bool     tNamed = false;       // javlja se i kao galaksija.local
static uint8_t  tState = TS_OFF, tReported = TS_OFF;
static bool     tDialPending = false;
static String   tHost;
static uint16_t tPort = 23;
static uint8_t  tReply[TERM_CHUNK + 16];
static uint8_t  tReplyLen = 0, tReplySeq = 0, tReplyType = 0;
static uint32_t tLastReq = 0, tLastRx = 0, tRingStart = 0;
static bool     tRinging = false;

// ---------- telnet, ANSI, UTF-8 ----------
static uint8_t  tnSt = 0, tnCmd = 0;
// OutSoftware BBS ima vlastiti zaslon za Galaksiju, puni ekran 32 x 16
static const char* OUTSOFT_HOST = "bbs.outsoftware.it";
static bool     tOutsoft = false;     // spojeni smo na taj BBS
static bool     tFull = false;        // stigao je ESC ~ g: BBS crta puni ekran
static uint8_t  tFullRow = 0;
static String   tWhy;                 // zadnji ishod spajanja, za web stranicu
static uint32_t tnSeen[8];            // opcije na koje smo vec odgovorili
static uint8_t  esSt = 0, esPar = 0;
static uint16_t esNum[2];
static uint32_t uCode = 0;
static uint8_t  uLeft = 0;

// ---------- zapis pocetka veze, za web stranicu /trace ----------
static const uint16_t TRACE_SZ = 1024;
static uint8_t  trcBuf[TRACE_SZ];
static uint8_t  trcFlag[TRACE_SZ / 4];  // 2 bita: 1 = salje Galaksija, 2 = prije toga stanka
static uint16_t trcN = 0;
static uint32_t trcLast = 0;
static void traceReset() {
  trcN = 0; trcLast = millis();
  memset(trcFlag, 0, sizeof(trcFlag));
}
static void traceByte(uint8_t b, bool tx) {
  if (trcN >= TRACE_SZ) return;
  uint32_t now = millis();
  uint8_t f = (tx ? 1 : 0) | (now - trcLast >= 400 ? 2 : 0);
  trcLast = now;
  trcFlag[trcN >> 2] |= (uint8_t)(f << ((trcN & 3) * 2));
  trcBuf[trcN++] = b;
}
static void termWrite(const uint8_t* p, uint16_t n) {
  for (uint16_t i = 0; i < n; i++) traceByte(p[i], true);
  bbsClient.write(p, n);
}

static void termResetStream() {
  tqHead = tqTail = 0;
  tnSt = 0; esSt = 0; uLeft = 0; nlSt = 0; nlPend = 0; nlText = false; tFull = false;
  memset(tnSeen, 0, sizeof(tnSeen));
  traceReset();
}

static uint8_t termMap(uint8_t c) {   // ASCII -> znakovi Galaksije, 0 = nema ga
  if (termLower) {
    switch (c) {
      case '\\': return 0x60;
      case '[':  return 0x7B;
      case '|':  return 0x7C;
      case ']':  return 0x7D;
      case '~':  return 0x7E;
      case '\'': return 0xC2;
      case '`':  return 0xC3;
      case '{':  return 0xC4;
      case '}':  return 0xC5;
      case '^':  return 0xC6;
      case '@':  return 0xC8;
    }
    if (c >= 'a' && c <= 'z') return c;
  }
  if (c >= 'a' && c <= 'z') c -= 32;
  switch (c) {
    case '[': case '{':  c = '('; break;
    case ']': case '}':  c = ')'; break;
    case '\\':           c = '/'; break;
    case '\'': case '`': c = '"'; break;
    case '|':            c = '!'; break;
    case '~': case '^':  c = '-'; break;
  }
  return (c >= 0x20 && c <= 0x5F) ? c : 0;
}
static void termGlyph(uint8_t c) {
  c = termMap(c);
  if (c) tqPut(c);
}

static void termUnicode(uint32_t u) {
  if (u < 0x80) { termGlyph((uint8_t)u); return; }
  if (termLower) {
    switch (u) {
      case 0x10D: tqPut(0xDB); return;
      case 0x107: tqPut(0xDC); return;
      case 0x17E: tqPut(0xDD); return;
      case 0x161: tqPut(0xDE); return;
      case 0x111: tqPut(0xC0); return;
      case 0x110: tqPut(0xC1); return;
      case 0xDF:  tqPut('s'); tqPut('s'); return;
      case 0x2018: case 0x2019: tqPut(0xC2); return;
    }
  }
  switch (u) {
    case 0x160: case 0x161: tqPut(0x5E); return;             // S kvacica
    case 0x10C: case 0x10D: tqPut(0x5B); return;             // C kvacica
    case 0x106: case 0x107: tqPut(0x5C); return;             // C crtica
    case 0x17D: case 0x17E: tqPut(0x5D); return;             // Z kvacica
    case 0x110: case 0x111: tqPut('D'); tqPut('J'); return;
    case 0xDF:              tqPut('S'); tqPut('S'); return;
    case 0xA0:              tqPut(' '); return;
    case 0x2018: case 0x2019: case 0x201C: case 0x201D: case 0x201E:
    case 0xAB: case 0xBB:   tqPut('"'); return;
    case 0x2013: case 0x2014: case 0x2212: tqPut('-'); return;
    case 0x2022: case 0xB7: tqPut('*'); return;
    case 0x2026: tqPut('.'); tqPut('.'); tqPut('.'); return;
    case 0x20AC: tqPut('E'); return;
  }
  if (u >= 0xC0 && u <= 0xFF) {       // latinica s naglascima
    static const char L1[] = "AAAAAAACEEEEIIIIDNOOOOO*OUUUUYTS"
                             "AAAAAAACEEEEIIIIDNOOOOO/OUUUUYTY";
    uint8_t l = (uint8_t)L1[u - 0xC0];
    if (termLower && u >= 0xE0 && l >= 'A' && l <= 'Z') l += 32;
    tqPut(l);
    return;
  }
  if (u >= 0x2500 && u <= 0x257F) {   // okviri
    bool h = (u == 0x2500 || u == 0x2501 || u == 0x2550);
    bool v = (u == 0x2502 || u == 0x2503 || u == 0x2551);
    tqPut(h ? '-' : v ? '!' : '+');
    return;
  }
  if (u >= 0x2580 && u <= 0x259F) { tqPut('#'); return; }
  if (u >= 0x300 && u <= 0x36F) return;
  tqPut('?');
}

static void termNewline() { nlFlush(); nlSt = 0; tqPut(13); }
static void termCR() {
  if (nlSt == 2) { nlSt = 0; return; }              // LF CR
  if (nlSt == 1) { if (nlPend < 8) nlPend++; return; }
  tqPut(13);
  nlSt = 1;
}
static void termLF() {
  if (nlSt == 1) {                                  // CR LF, CR CR LF
    nlPend = nlPend ? (uint8_t)(nlPend - 1) : 0;
    nlFlush();
    nlSt = 0;
    return;
  }
  tqPut(13);
  nlSt = 2;
}

static void termAnsiEnd(uint8_t c) {
  uint16_t n = esNum[0];
  switch (c) {
    case 'J': if (n == 2) tqPut(12); break;
    case 'H': case 'f':
      if (n > 1 && nlText) termNewline();           // red je vec prazan: ne treba novi
      break;
    case 'B': termLF(); break;
    case 'E': termNewline(); break;
    case 'C':
      if (n == 0) n = 1;
      if (n > 32) n = 32;
      while (n--) tqPut(' ');
      break;
    default: break;                   // boje i ostalo se preskace
  }
}

static void termChar(uint8_t b) {
  if (esSt == 1) {                    // iza ESC
    if (b == '[') { esSt = 2; esPar = 0; esNum[0] = esNum[1] = 0; }
    else if (b == '(' || b == ')') esSt = 3;
    else if (b == '~') esSt = 4;
    else esSt = 0;
    return;
  }
  if (esSt == 3) { esSt = 0; return; }
  if (esSt >= 4) {                    // ESC ~ g C | P red stupac | R | N
    switch (esSt) {
      case 4: esSt = (b == 'g') ? 5 : 0; return;
      case 5:
        esSt = 0;
        if (b != 'C' && b != 'P' && b != 'R' && b != 'N') return;
        if (!tFull) { tFull = true; tqPut(0x0E); }
        if (b == 'C') tqPut(12);
        if (b == 'P') esSt = 6;       // R i N su inverzno: Galaksija to nema
        return;
      case 6: tFullRow = b > 15 ? 15 : b; esSt = 7; return;
      default:
        esSt = 0;
        tqPut(0x10); tqPut((uint8_t)(0x20 + tFullRow)); tqPut((uint8_t)(0x20 + (b > 31 ? 31 : b)));
        return;
    }
  }
  if (esSt == 2) {
    if (b >= '0' && b <= '9') {
      if (esPar < 2 && esNum[esPar] < 1000) esNum[esPar] = (uint16_t)(esNum[esPar] * 10 + (b - '0'));
    } else if (b == ';') { if (esPar < 2) esPar++; }
    else if (b >= 0x40 && b <= 0x7E) { esSt = 0; termAnsiEnd(b); }
    else if (b < 0x20) esSt = 0;
    return;
  }

  if (tFull && (b >= 0x80 || b == 29 || b == 127)) {
    if (b == 29) tqPut(29);
    else if (b == 127) tqPut(8);
    else tqPut(b <= 0xBF ? b : '?');  // 80-BF su blok-znakovi Galaksije
    return;
  }

  if (uLeft) {
    if ((b & 0xC0) == 0x80) {
      uCode = (uCode << 6) | (b & 0x3F);
      if (--uLeft == 0) termUnicode(uCode);
      return;
    }
    uLeft = 0;
  }

  if (b == 27) { esSt = 1; return; }
  if (b == 13) { termCR(); return; }
  if (b == 10) { termLF(); return; }
  if (b == 12 || b == 8) { tqPut(b); return; }
  if (b == 127) { tqPut(8); return; }
  if (b == 9) { tqPut(' '); tqPut(' '); return; }
  if (b < 32) return;
  if (b < 0x80) { termGlyph(b); return; }
  if ((b & 0xE0) == 0xC0) { uCode = b & 0x1F; uLeft = 1; return; }
  if ((b & 0xF0) == 0xE0) { uCode = b & 0x0F; uLeft = 2; return; }
  if ((b & 0xF8) == 0xF0) { uCode = b & 0x07; uLeft = 3; return; }
}

static void termTelnetAnswer(uint8_t cmd, uint8_t opt) {
  // na svaku opciju odgovaramo jednom, da ne nastane petlja
  if (cmd != 0xFB && cmd != 0xFD) return;
  uint8_t key = opt;
  if (cmd == 0xFD) key ^= 0x80;
  if (tnSeen[key >> 5] & (1UL << (key & 31))) return;
  tnSeen[key >> 5] |= (1UL << (key & 31));

  uint8_t r[3] = { 0xFF, 0, opt };
  if (cmd == 0xFB) r[1] = (opt == 0 || opt == 1 || opt == 3) ? 0xFD : 0xFE;   // WILL -> DO/DONT
  else             r[1] = (opt == 0 || opt == 3 || opt == 31) ? 0xFB : 0xFC;  // DO -> WILL/WONT
  termWrite(r, 3);
  if (cmd == 0xFD && opt == 31) {     // velicina ekrana
    const uint8_t naws[9] = { 0xFF, 0xFA, 31, 0, 32, 0, (uint8_t)(tOutsoft ? 16 : 14), 0xFF, 0xF0 };
    termWrite(naws, 9);
  }
}

static void termNetByte(uint8_t b) {
  switch (tnSt) {
    case 0: if (b == 0xFF) tnSt = 1; else termChar(b); return;
    case 1:
      if (b >= 0xFB && b <= 0xFE) { tnCmd = b; tnSt = 2; }
      else if (b == 0xFA) tnSt = 3;
      else tnSt = 0;
      return;
    case 2: tnSt = 0; termTelnetAnswer(tnCmd, b); return;
    case 3: if (b == 0xFF) tnSt = 4; return;           // SB ... IAC SE
    case 4: tnSt = (b == 0xF0) ? 0 : 3; return;
  }
}

// ---------- imenik ----------
static String termLoadFile(const char* path, const char* def) {
  File f = LittleFS.open(path, "r");
  if (!f) return String(def);
  String s = f.readString();
  f.close();
  return s;
}
static bool termSaveFile(const char* path, const String& s) {
  File f = LittleFS.open(path, "w");
  if (!f) return false;
  bool ok = f.print(s) == s.length();
  f.close();
  return ok;
}

static bool termDirEntry(uint8_t idx, String& name, String& host, uint16_t& port) {
  String all = termLoadFile(TERM_DIR_FILE, TERM_DIR_DEFAULT);
  int pos = 0;
  while (pos < (int)all.length()) {
    int e = all.indexOf('\n', pos);
    if (e < 0) e = all.length();
    String line = all.substring(pos, e);
    pos = e + 1;
    line.trim();
    int a = line.indexOf('|');
    if (a <= 0) continue;
    int b = line.indexOf('|', a + 1);
    String h = (b < 0) ? line.substring(a + 1) : line.substring(a + 1, b);
    h.trim();
    if (h.length() == 0) continue;
    if (idx--) continue;
    name = line.substring(0, a); name.trim();
    host = h;
    long p = (b < 0) ? 23 : line.substring(b + 1).toInt();
    port = (p > 0 && p < 65536) ? (uint16_t)p : 23;
    return true;
  }
  return false;
}

// ---------- brzi tekstovi: 9 po BBS-u, svaki u svojem retku ----------
static const uint8_t TERM_QUICK_MAX = 180;    // bajtova po tekstu (60 znakova)
static String tQuick;                         // tekstovi BBS-a na koji smo spojeni
static String tQuickFile;
static uint8_t tEnter = 3;                    // ENTER za ovaj BBS: 0-2 kao termEnter, 3 = opca postavka
static bool    tKeys = false;                 // ovaj BBS pocinje sa slanjem svake tipke odmah
static uint8_t enterNow() { return tEnter <= 2 ? tEnter : termEnter; }

static String termQuickPath(const String& host, uint16_t port) {
  String k = host + ":" + String((int)port);
  k.toLowerCase();
  uint32_t h = 2166136261UL;
  for (size_t i = 0; i < k.length(); i++) h = (h ^ (uint8_t)k[i]) * 16777619UL;
  char n[20];
  snprintf(n, sizeof(n), "/q%08lx.cfg", (unsigned long)h);
  return String(n);
}
static String termQuickText(const String& all, uint8_t idx) {
  int pos = 0;
  while (idx--) {
    pos = all.indexOf('\n', pos);
    if (pos < 0) return String();
    pos++;
  }
  int e = all.indexOf('\n', pos);
  return e < 0 ? all.substring(pos) : all.substring(pos, e);
}

// brzi tekst za ekran, i s malim slovima ako ih ekran ima
static uint8_t termAscii(const String& s, uint8_t* out, uint8_t maxLen);
static uint8_t termScreen(const String& s, uint8_t* out, uint8_t maxLen) {
  if (!termLower) return termAscii(s, out, maxLen);
  uint8_t n = 0;
  for (size_t i = 0; i < s.length() && n < maxLen; i++) {
    uint8_t c = (uint8_t)s[i];
    if (c < 0x80) c = termMap(c);
    else if ((c == 0xC4 || c == 0xC5) && i + 1 < s.length()) {
      uint8_t d = (uint8_t)s[++i];
      static const uint8_t T[10][3] = {
        {0xC4,0x8C,0x5B}, {0xC4,0x8D,0xDB}, {0xC4,0x86,0x5C}, {0xC4,0x87,0xDC}, {0xC4,0x90,0xC1},
        {0xC4,0x91,0xC0}, {0xC5,0xBD,0x5D}, {0xC5,0xBE,0xDD}, {0xC5,0xA0,0x5E}, {0xC5,0xA1,0xDE} };
      uint8_t g = '?';
      for (uint8_t k = 0; k < 10; k++) if (T[k][0] == c && T[k][1] == d) g = T[k][2];
      c = g;
    } else continue;
    if (c) out[n++] = c;
  }
  return n;
}

// deseti red iste datoteke su postavke BBS-a: ENTER (0-2 ili -) i tipke (0-1)
static uint8_t termOptEnter(const String& all) {
  String o = termQuickText(all, 9);
  return (o.length() && o[0] >= '0' && o[0] <= '2') ? (uint8_t)(o[0] - '0') : 3;
}
static bool termOptKeys(const String& all) {
  String o = termQuickText(all, 9);
  return o.length() > 1 && o[1] == '1';
}

// tekst za ekran Galaksije (velika slova, bez UTF-8 repova)
static uint8_t termAscii(const String& s, uint8_t* out, uint8_t maxLen) {
  uint8_t n = 0;
  for (size_t i = 0; i < s.length() && n < maxLen; i++) {
    uint8_t c = (uint8_t)s[i];
    if (c == 0xC4 || c == 0xC5) {
      if (i + 1 >= s.length()) break;
      uint8_t d = (uint8_t)s[++i];
      if (c == 0xC5 && (d == 0xA0 || d == 0xA1)) c = 0x5E;
      else if (c == 0xC5 && (d == 0xBD || d == 0xBE)) c = 0x5D;
      else if (c == 0xC4 && (d == 0x8C || d == 0x8D)) c = 0x5B;
      else if (c == 0xC4 && (d == 0x86 || d == 0x87)) c = 0x5C;
      else if (c == 0xC4 && (d == 0x90 || d == 0x91)) c = 'D';
      else c = '?';
    } else if (c >= 'a' && c <= 'z') c -= 32;
    if (c < 0x20 || c > 0x5F) continue;
    out[n++] = c;
  }
  return n;
}

// ---------- veza ----------
static void termHangup() {
  bbsClient.stop();
  tDialPending = false;
  termResetStream();
  tState = TS_OFF;
}
static void termDial(const String& host, uint16_t port) {
  termHangup();
  tHost = host; tPort = port;
  tState = TS_DIALING;
  tDialPending = true;
}

static void termSendText(const uint8_t* p, uint8_t len) {
  if (tState != TS_ONLINE) return;
  uint8_t out[TERM_MAXREQ * 2 + 2];
  uint16_t n = 0;
  for (uint8_t i = 0; i < len; i++) {
    uint8_t c = p[i];
    if (tFull) {                      // taj BBS trazi sam CR i 1D za brisanje
      static const char yu[] = "CCZS";
      if (c == 8) c = 29;
      else if (c >= 0x5B && c <= 0x5E) c = (uint8_t)yu[c - 0x5B];
      else if (c >= 0xDB && c <= 0xDE) c = (uint8_t)(yu[c - 0xDB] + 32);
      else if (c == 0xC0) c = 'd';
      else if (c == 0xC1) c = 'D';
      out[n++] = c;
      continue;
    }
    switch (c) {
      case 13:
        if (enterNow() != 2) out[n++] = 13;
        if (enterNow() != 1) out[n++] = 10;
        break;
      case 0x5B: out[n++] = 0xC4; out[n++] = 0x8C; break;
      case 0x5C: out[n++] = 0xC4; out[n++] = 0x86; break;
      case 0x5D: out[n++] = 0xC5; out[n++] = 0xBD; break;
      case 0x5E: out[n++] = 0xC5; out[n++] = 0xA0; break;
      case 0xDB: out[n++] = 0xC4; out[n++] = 0x8D; break;
      case 0xDC: out[n++] = 0xC4; out[n++] = 0x87; break;
      case 0xDD: out[n++] = 0xC5; out[n++] = 0xBE; break;
      case 0xDE: out[n++] = 0xC5; out[n++] = 0xA1; break;
      case 0xC0: out[n++] = 0xC4; out[n++] = 0x91; break;
      case 0xC1: out[n++] = 0xC4; out[n++] = 0x90; break;
      default:   out[n++] = c;
    }
  }
  if (n) termWrite(out, n);
}

// brzi tekst ide tocno kako je upisan, a iza njega ENTER
static void termSendQuick(uint8_t idx) {
  if (tState != TS_ONLINE) return;
  String t = termQuickText(tQuick, idx);
  if (!t.length()) return;
  if (tFull) {                        // OutSoftware: samo ASCII
    String a;
    for (size_t i = 0; i < t.length(); i++) {
      uint8_t c = (uint8_t)t[i];
      if (c < 0x80) { a += (char)c; continue; }
      if ((c != 0xC4 && c != 0xC5) || i + 1 >= t.length()) continue;
      uint8_t d = (uint8_t)t[++i];
      if (c == 0xC4 && (d == 0x8C || d == 0x86)) a += 'C';
      else if (c == 0xC4 && (d == 0x8D || d == 0x87)) a += 'c';
      else if (c == 0xC4 && d == 0x90) a += 'D';
      else if (c == 0xC4 && d == 0x91) a += 'd';
      else if (c == 0xC5 && d == 0xA0) a += 'S';
      else if (c == 0xC5 && d == 0xA1) a += 's';
      else if (c == 0xC5 && d == 0xBD) a += 'Z';
      else if (c == 0xC5 && d == 0xBE) a += 'z';
    }
    t = a;
  }
  if (tFull || enterNow() != 2) t += '\r';
  if (!tFull && enterNow() != 1) t += '\n';
  termWrite((const uint8_t*)t.c_str(), (uint16_t)t.length());
}

// ---------- odgovori ----------
static void termTransmit() {
  gal.write(tReply, tReplyLen);
  gal.flush();
}
static void termReply(uint8_t type, uint8_t seq, const uint8_t* pay, uint8_t len) {
  uint8_t n = 0;
  tReply[n++] = 0; tReply[n++] = 0;
  tReply[n++] = 0xFF; tReply[n++] = 0xD7;
  uint8_t start = n;
  tReply[n++] = type; tReply[n++] = seq; tReply[n++] = len;
  for (uint8_t i = 0; i < len; i++) tReply[n++] = pay[i];
  uint8_t s1 = 0x5A, s2 = 0;
  for (uint8_t i = start; i < n; i++) { s1 = (uint8_t)(s1 + tReply[i]); s2 = (uint8_t)(s2 + s1); }
  tReply[n++] = s1; tReply[n++] = s2;
  tReplyLen = n; tReplySeq = seq; tReplyType = type;
  termTransmit();
}
static void termReplyData(uint8_t type, uint8_t seq) {
  uint8_t pay[TERM_CHUNK + 2] = {0};
  uint8_t n = 2;
  while (n < sizeof(pay) && tqCount()) pay[n++] = tqGet();
  bool more = tqCount() > 0;
  // prekid javljamo tek kad je sav tekst isporucen
  bool draining = more && tState == TS_OFF;
  pay[0] = draining ? (uint8_t)TS_ONLINE : tState;
  pay[1] = (more ? 1 : 0) | (termLower ? 2 : 0) | (tKeys ? 4 : 0);
  tReported = pay[0];
  termReply(type, seq, pay, n);
}

static void termHandle(uint8_t type, uint8_t seq, const uint8_t* p, uint8_t len) {
  tLastReq = millis();
  tRinging = false;
  delayMicroseconds(300);             // Galaksija prelazi sa slanja na prijem

  if (type != 'I' && tReplyLen && seq == tReplySeq && type == tReplyType) {
    termTransmit();
    tLastReq = millis();
    return;
  }

  uint8_t pay[TERM_CHUNK + 2] = {0};
  uint8_t n = 0;
  switch (type) {
    case 'I': {
      termHangup();
      String s;
      if (WiFi.getMode() == WIFI_AP)            s = "BEZ WIFI: 192.168.4.1/wifi";
      else if (WiFi.status() != WL_CONNECTED)   s = "WIFI NIJE SPOJEN";
      else                                      s = (tNamed ? "GALAKSIJA.LOCAL " : "WEMOS ") + WiFi.localIP().toString();  // stane i najdulja adresa: 31 znak
      n = termAscii(s, pay, 31);
      termReply(type, seq, pay, n);
      break;
    }
    case 'L': {
      String name, host; uint16_t port;
      if (len == 1 && termDirEntry(p[0], name, host, port)) {
        n = termAscii(name, pay, 28);
        if (n == 0) pay[n++] = '?';
      }
      termReply(type, seq, pay, n);
      break;
    }
    case 'K': {
      String name, host; uint16_t port;
      if (len == 1 && termDirEntry(p[0], name, host, port)) termDial(host, port);
      else { termHangup(); tState = TS_FAILED; }
      termReply(type, seq, pay, 0);
      tReported = TS_DIALING;
      break;
    }
    case 'C': {
      String h; long port = 23;
      for (uint8_t i = 0; i < len; i++) h += (char)p[i];
      h.trim(); h.toLowerCase();
      int c = h.lastIndexOf(':');
      if (c >= 0) { port = h.substring(c + 1).toInt(); h = h.substring(0, c); h.trim(); }
      if (h.length() && port > 0 && port < 65536) termDial(h, (uint16_t)port);
      else { termHangup(); tState = TS_FAILED; }
      termReply(type, seq, pay, 0);
      tReported = TS_DIALING;
      break;
    }
    case 'S':
      termReplyData(type, seq);       // prvo odgovor, mreza zna potrajati
      termSendText(p, len);
      break;
    case 'G':
      if (len == 1 && p[0] < 9) n = termScreen(termQuickText(tQuick, p[0]), pay, 60);
      termReply(type, seq, pay, n);
      break;
    case 'V':
      termReplyData(type, seq);
      if (len >= 1 && p[0] < 9) { termSendText(p + 1, (uint8_t)(len - 1)); termSendQuick(p[0]); }
      break;
    case 'P':
      termReplyData(type, seq);
      break;
    case 'H':
      termHangup();
      tReported = TS_OFF;
      termReply(type, seq, pay, 0);
      break;
    case 'Q':
      termHangup();
      tReported = TS_OFF;
      termReply(type, seq, pay, 0);
      tReplyLen = 0;
      mode = MODE_PROTO;
      break;
    default: break;
  }
  tLastReq = millis();
}

// ---------- prijem okvira od Galaksije ----------
static uint8_t trSt = 0, trLen = 0, trIdx = 0;
static uint8_t trBuf[TERM_MAXREQ + 5];

void termEnterMode() {                // klasicni okvir __TERM2__
  if (mode != MODE_TERM) {
    termHangup();
    tReported = TS_OFF;
    tReplyLen = 0;
  }
  mode = MODE_TERM;
  trSt = 0;
  tLastReq = millis();
}

// vraca true ako je bajt dio TERM2 okvira
bool termRxByte(uint8_t b) {
  static uint32_t lastByte = 0;
  uint32_t now = millis();
  if (trSt >= 2 && now - lastByte > 50) trSt = 0;     // prekinut okvir
  lastByte = now;
  switch (trSt) {
    case 0: if (b == 0xFF) trSt = 1; return false;
    case 1:
      if (b == 0xD7) { trSt = 2; trIdx = 0; return true; }
      if (b != 0xFF) trSt = 0;
      return false;
    default:
      trBuf[trIdx++] = b;
      if (trIdx == 3) {
        trLen = b;
        if (trLen > TERM_MAXREQ) { trSt = 0; return true; }
      }
      if (trIdx >= 3 && trIdx == trLen + 5) {
        trSt = 0;
        uint8_t s1 = 0x5A, s2 = 0;
        for (uint8_t i = 0; i < trLen + 3; i++) { s1 = (uint8_t)(s1 + trBuf[i]); s2 = (uint8_t)(s2 + s1); }
        if (s1 == trBuf[trLen + 3] && s2 == trBuf[trLen + 4])
          termHandle(trBuf[0], trBuf[1], trBuf + 3, trLen);
      }
      return true;
  }
}

// OLD# ili SAVE# dok je Wemos ostao u TERM2 (Galaksija je resetirana)
bool termIsTapeCommand(uint8_t b) {
  return trSt == 0 && (b == 0xA3 || b == 0xC7) && millis() - tLastReq > 1000;
}

// ---------- iz petlje loop() ----------
void termTick() {
  if (mode != MODE_TERM) return;

  if (tDialPending) {
    tDialPending = false;
    String h = tHost; h.toLowerCase();
    tOutsoft = (h == OUTSOFT_HOST);
    tWhy = h + ":" + String((int)tPort);
    tQuickFile = termQuickPath(h, tPort);
    tQuick = termLoadFile(tQuickFile.c_str(), "");
    tEnter = termOptEnter(tQuick);
    tKeys = termOptKeys(tQuick);
    bbsClient.setTimeout(8000);
    if (bbsClient.connect(h.c_str(), tPort)) {
      bbsClient.setNoDelay(true);
      bbsClient.keepAlive(60, 15, 4); // odrzava vezu u mirovanju i otkriva mrtvu
      bbsClient.setTimeout(1000);
      tWhy += " connected";
      termResetStream();
      tState = TS_ONLINE;
    } else {
      tWhy += " refused or not reachable";
      bbsClient.stop();
      tState = TS_FAILED;
    }
  }

  if (tState == TS_ONLINE) {
    // citaj samo dok ima mjesta: TCP sam zaustavi posiljatelja
    while (tqFree() >= 40 && bbsClient.available()) {
      int c = bbsClient.read();
      if (c < 0) break;
      traceByte((uint8_t)c, false);
      termNetByte((uint8_t)c);
      tLastRx = millis();
    }
    if (!bbsClient.connected() && !bbsClient.available()) {
      bbsClient.stop();
      tState = TS_OFF;
    }
  }

  // zvono
  uint32_t now = millis();
  bool news = (tState != tReported) ||
              tqCount() >= TERM_CHUNK ||
              (tqCount() > 0 && now - tLastRx >= 15);
  if (tRinging) {
    if (gal.available() || now - tRingStart >= TERM_RING_MS) { tRinging = false; return; }
    const uint8_t z[4] = { 0, 0, 0, 0 };
    gal.write(z, 4);
  } else if (news && now - tLastReq >= 5 && now - tRingStart >= TERM_RING_GAP) {
    tRinging = true;
    tRingStart = now;
  } else if (news && now - tLastReq >= 5 && (int32_t)(tLastReq - tRingStart) > 0) {
    tRinging = true;                  // prethodno zvono je odradjeno
    tRingStart = now;
  }
}

// ---------- web: imenik, ENTER i WiFi ----------
static String termEsc(const String& s) {
  String o;
  for (size_t i = 0; i < s.length(); i++) {
    char c = s[i];
    if (c == '<') o += "&lt;"; else if (c == '>') o += "&gt;";
    else if (c == '&') o += "&amp;"; else if (c == '"') o += "&quot;";
    else if (c == '\'') o += "&#39;";
    else o += c;
  }
  return o;
}

void handleBbsPage() {
  pageStart("BBS directory", 'b');
  if (server.hasArg("saved")) out(F("<p class='note'>Directory saved. On the Galaksija, press O to refresh the list.</p>"));
  out(F("<h1>BBS directory</h1><p class='soft'>BBS Terminal 2 shows the first 9 entries. Press the number on the Galaksija to connect.</p>"
        "<form method='POST' action='/bbs' id='f'><noscript><p>One BBS per line: NAME|address|port</p></noscript>"
        "<div id='rows'></div><textarea name='dir' rows='12' aria-label='BBS list'>"));
  out(termEsc(termLoadFile(TERM_DIR_FILE, TERM_DIR_DEFAULT)));
  out(F("</textarea><div class='bar'><button type='button' class='quiet' id='add' hidden>Add a BBS</button></div>"
        "<p><label>ENTER on the Galaksija sends <select name='enter'>"));
  static const char* const names[3] = { "CR LF", "CR", "LF" };
  for (uint8_t i = 0; i < 3; i++)
    out("<option value='" + String((int)i) + (termEnter == i ? "' selected>" : "'>") + names[i] + "</option>");
  out(F("</select></label><br><span class='soft'>If a BBS skips pages, try CR.</span></p>"));
  out(String("<p><label>Screen letters <select name='lower'><option value='0'") + (termLower ? "" : " selected") +
      ">Uppercase only</option><option value='1'" + (termLower ? " selected" : "") + ">Upper and lower case</option></select></label>");
  out(F("<br><span class='soft'>Lower case needs a Galaksija 2024 with the BBS2 character EPROM. With the standard EPROM, small letters show as wrong characters.</span></p>"
        "<div class='bar'><button>Save directory</button></div></form>"
        "<h2>Settings and quick texts</h2><p class='soft'>Choose a BBS to set how its keys work and to save up to 9 texts that you send with BRK and a number.</p><ul class='files'>"));
  { String name, host; uint16_t port;
    for (uint8_t i = 0; i < 40 && termDirEntry(i, name, host, port); i++) {
      uint8_t n = 0;
      String q = termLoadFile(termQuickPath(host, port).c_str(), "");
      for (uint8_t k = 0; k < 9; k++) if (termQuickText(q, k).length()) n++;
      out("<li><a class='name' href='/quick?n=" + String((int)i) + "'>" + termEsc(name) + "</a><span class='size'>" +
          (termOptKeys(q) ? "Single keys, " : "") + (termOptEnter(q) == 1 ? "CR, " : termOptEnter(q) == 2 ? "LF, " : termOptEnter(q) == 0 ? "CR LF, " : "") +
          (n ? String((int)n) + (n == 1 ? " text" : " texts") : String("no texts")) + "</span></li>");
    }
  }
  out(F("</ul><h2>Last connection</h2><p>"));
  out(tWhy.length() ? termEsc(tWhy) : String("None since the Wemos started."));
  out(F("</p><p><a href='/trace'>Show the connection data</a></p><script>(function(){var t=document.querySelector('textarea'),R=document.getElementById('rows'),A=document.getElementById('add');"
        "function el(p,v,n,m){var i=document.createElement('input');i.value=v||'';i.placeholder=p;i.setAttribute('aria-label',n);i.maxLength=m;return i}"
        "function num(){[].forEach.call(R.querySelectorAll('.bbs:not(.head)'),function(r,i){r.firstChild.textContent=i<9?i+1:''})}"
        "function row(a){var d=document.createElement('div'),s=document.createElement('span'),b=document.createElement('button');d.className='bbs';"
        "b.type='button';b.className='quiet';b.textContent='Remove';b.onclick=function(){d.remove();num()};"
        "var p=el('23',a[2],'Port',5);p.inputMode='numeric';p.pattern='[0-9]*';"
        "d.append(s,el('Name',a[0],'Name',28),el('bbs.example.com',a[1],'Address',80),p,b);R.append(d);num();return d}"
        "R.innerHTML=\"<div class='bbs head'><i></i><div>Name</div><div>Address</div><div>Port</div></div>\";"
        "t.value.split('\\n').forEach(function(l){var a=l.split('|');if(a.length>1)row(a)});t.hidden=true;A.hidden=false;"
        "A.onclick=function(){row([]).children[1].focus()};"
        "document.getElementById('f').onsubmit=function(){var o=[];[].forEach.call(R.querySelectorAll('.bbs:not(.head)'),function(r){"
        "var v=[].map.call(r.querySelectorAll('input'),function(i){return i.value.replace(/\\|/g,'').trim()});"
        "if(v[1])o.push((v[0]||v[1])+'|'+v[1]+'|'+(v[2]||23))});t.value=o.join('\\n')+'\\n'}})()</script>"));
  pageEnd();
}
void handleBbsSave() {
  bool ok = true;
  if (server.hasArg("dir")) {
    String d = server.arg("dir");
    d.replace("\r", "");
    if (d.length() > 2000) { messagePage(413, "The directory is too long", "Remove some entries and save again. <a href='/bbs'>Back to the directory</a>", 'b'); return; }
    ok = termSaveFile(TERM_DIR_FILE, d);
  }
  if (server.hasArg("enter")) {
    long e = server.arg("enter").toInt();
    if (e >= 0 && e <= 2) {
      termEnter = (uint8_t)e;
      if (server.hasArg("lower")) termLower = server.arg("lower") == "1";
      ok = termSaveFile(TERM_OPT_FILE, String(e) + (termLower ? "\n1\n" : "\n0\n")) && ok;
    }
  }
  if (!ok) { messagePage(500, "The directory was not saved", "The storage may be full. Delete a program and try again.", 'b'); return; }
  server.sendHeader("Location", "/bbs?saved=1");
  server.send(303);
}

void handleTracePage() {
  pageStart("Connection data", 'b');
  out(F("<h1>Connection data</h1><p class='soft'>The first 1024 bytes of the last connection, as they came and went. "
        "BBS is what the BBS sent, GAL is what the Galaksija sent.</p>"
        "<p>This can include a password if you logged in. Check it before you share it.</p><pre style='overflow-x:auto'>"));
  String hex, txt;
  uint8_t n = 0, dir = 0;
  for (uint16_t i = 0; i <= trcN; i++) {
    uint8_t f = i < trcN ? (trcFlag[i >> 2] >> ((i & 3) * 2)) & 3 : 2;
    if (n && (n == 16 || (f & 2) || (f & 1) != dir)) {
      while (n++ < 16) hex += "   ";
      out(String(dir ? "GAL " : "BBS ") + hex + " " + termEsc(txt) + "\n");
      hex = ""; txt = ""; n = 0;
    }
    if (i == trcN) break;
    if ((f & 2) && i) out("--- pause ---\n");
    dir = f & 1;
    char h[5];
    snprintf(h, sizeof(h), "%02X ", trcBuf[i]);
    hex += h;
    txt += (trcBuf[i] >= 32 && trcBuf[i] < 127) ? (char)trcBuf[i] : '.';
    n++;
  }
  if (!trcN) out(F("Nothing yet. Connect to a BBS first."));
  out(F("</pre><p><a href='/trace'>Refresh</a> &nbsp; <a href='/bbs'>Back to the directory</a></p>"));
  pageEnd();
}

void handleQuickPage() {
  String name, host; uint16_t port;
  long i = server.arg("n").toInt();
  if (i < 0 || i > 39 || !termDirEntry((uint8_t)i, name, host, port)) {
    messagePage(404, "That BBS is not in the directory", "<a href='/bbs'>Back to the directory</a>", 'b'); return;
  }
  String q = termLoadFile(termQuickPath(host, port).c_str(), "");
  pageStart("BBS settings", 'b');
  if (server.hasArg("saved")) out(F("<p class='note'>Saved. ENTER and quick texts work right away. The keys setting starts with the next connection.</p>"));
  out("<h1>" + termEsc(name) + "</h1><form method='POST' action='/quick'>");
  { uint8_t e = termOptEnter(q);
    static const char* const names[4] = {"CR LF", "CR", "LF", "Same as on the directory page"};
    static const uint8_t order[4] = {3, 0, 1, 2};
    out(F("<p><label>ENTER sends <select name='enter'>"));
    for (uint8_t k = 0; k < 4; k++)
      out("<option value='" + String((int)order[k]) + (e == order[k] ? "' selected>" : "'>") + names[order[k]] + "</option>");
    out(String("</select></label></p><p><label>Send keys <select name='keys'><option value='0'") + (termOptKeys(q) ? "" : " selected") +
        ">After ENTER</option><option value='1'" + (termOptKeys(q) ? " selected" : "") + ">At once, one by one</option></select></label>"
        "<br><span class='soft'>Choose \"At once\" if the BBS starts with single-key questions, such as 40 or 80 columns. "
        "BRK and T on the Galaksija changes it until you disconnect.</span></p>");
  }
  out(F("<h2>Quick texts</h2><p class='soft'>While connected, press BRK and a number to send that text with ENTER. BRK and B shows the list. "
        "Anything you have already typed is sent in front of it.</p>"
        "<p>Don't save passwords here. Anyone on your network can open this page.</p>"));
  out("<input type='hidden' name='n' value='" + String((int)i) + "'><input type='hidden' name='to' value='" +
      termEsc(host) + ":" + String((int)port) + "'>");
  for (uint8_t k = 0; k < 9; k++) {
    String d((int)(k + 1));
    out("<label class='field'>Text " + d + "<input name='t" + d + "' maxlength='60' autocapitalize='none' autocomplete='off' value='" +
        termEsc(termQuickText(q, k)) + "'></label>");
  }
  out(F("<div class='bar'><button>Save</button><a href='/bbs'>Back to the directory</a></div></form>"));
  pageEnd();
}
void handleQuickSave() {
  String name, host; uint16_t port;
  long i = server.arg("n").toInt();
  if (i < 0 || i > 39 || !termDirEntry((uint8_t)i, name, host, port) || server.arg("to") != host + ":" + String((int)port)) {
    messagePage(409, "The directory has changed", "Open the BBS again from the <a href='/bbs'>BBS directory</a>.", 'b'); return;
  }
  String all;
  for (uint8_t k = 1; k <= 9; k++) {
    String v = server.arg("t" + String((int)k)), c;
    for (size_t x = 0; x < v.length(); x++) if ((uint8_t)v[x] >= 0x20 && (uint8_t)v[x] != 0x7F) c += v[x];
    if (c.length() > TERM_QUICK_MAX) { messagePage(413, "One of the texts is too long", "Text " + String((int)k) + " can have at most 60 characters. Go back and shorten it.", 'b'); return; }
    c.trim();
    all += c; all += '\n';
  }
  String oe = server.arg("enter");
  all += (oe == "0" || oe == "1" || oe == "2") ? oe : String("-");
  all += server.arg("keys") == "1" ? "1\n" : "0\n";
  String path = termQuickPath(host, port);
  if (!termSaveFile(path.c_str(), all)) { messagePage(500, "The settings were not saved", "The storage may be full. Delete a program and try again.", 'b'); return; }
  if (path == tQuickFile) { tQuick = all; tEnter = termOptEnter(all); }   // vrijedi i u otvorenoj vezi
  server.sendHeader("Location", "/quick?saved=1&n=" + String((int)i));
  server.send(303);
}

void handleWifiPage() {
  pageStart("WiFi", 'w');
  out(F("<h1>WiFi</h1><p class='soft'>"));
  if (WiFi.status() == WL_CONNECTED) out("Connected to " + termEsc(WiFi.SSID()) + ".");
  else out(F("Not connected. The Wemos is running its own network."));
  out(F("</p><form method='POST' action='/wifi'>"
        "<label class='field'>Network name<input name='ssid' maxlength='32' required autocapitalize='none' autocorrect='off'></label>"
        "<label class='field'>Password<input name='pass' type='password' maxlength='64' autocomplete='off'></label>"
        "<p class='soft'>Only 2.4 GHz networks work. The Wemos restarts after saving. If it can't connect within 15 seconds, "
        "it opens its own network, GALAKSIJA-LOADER, at 192.168.4.1.</p>"
        "<button>Save and restart</button></form>"));
  pageEnd();
}
void handleWifiSave() {
  String ssid = server.arg("ssid"), pass = server.arg("pass");
  if (ssid.length() == 0) { messagePage(400, "Enter the network name", "<a href='/wifi'>Back to WiFi</a>", 'w'); return; }
  if (!termSaveFile(TERM_WIFI_FILE, ssid + "\n" + pass)) { messagePage(500, "The network was not saved", "The storage may be full. Delete a program and try again.", 'w'); return; }
  messagePage(200, "Network saved", "The Wemos is restarting and will connect to " + termEsc(ssid) +
              ". Its address may change. The directory screen on the Galaksija shows the new one. You can also use http://galaksija.local.", 'w');
  delay(500);
  ESP.restart();
}

// mreza spremljena preko weba ima prednost pred onom u izvornom kodu
void termWifi(String& ssid, String& pass) {
  String w = termLoadFile(TERM_WIFI_FILE, "");
  int e = w.indexOf('\n');
  if (e > 0) { ssid = w.substring(0, e); pass = w.substring(e + 1); }
}

void termSetup() {
  String o = termLoadFile(TERM_OPT_FILE, "0");
  long e = o.toInt();
  termLower = o.indexOf("\n1") >= 0;
  if (e >= 0 && e <= 2) termEnter = (uint8_t)e;
  server.on("/bbs",  HTTP_GET,  handleBbsPage);
  server.on("/bbs",  HTTP_POST, handleBbsSave);
  server.on("/trace", HTTP_GET,  handleTracePage);
  server.on("/quick", HTTP_GET,  handleQuickPage);
  server.on("/quick", HTTP_POST, handleQuickSave);
  server.on("/wifi", HTTP_GET,  handleWifiPage);
  server.on("/wifi", HTTP_POST, handleWifiSave);
}
