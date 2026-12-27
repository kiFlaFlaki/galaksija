; ============================================================
; GALAKSIJA BBS TERMINAL 2  (Galaksija 40, 32x16)
; Prema izvornom BBS klijentu: Aleksandar Miladinovic, 2026
; ------------------------------------------------------------
; Prevodjenje:
;   pasmo BBS2.asm BBS2.bin
;   python gal_build_gtp.py --bin BBS2.bin --out BBS2.gtp
;
; Potreban je firmware galaksija_loader s datotekom
; galaksija_term.h (mod rada TERM2).
;
; EKRAN
;   redovi 0-15  tekst (prelamanje po rijecima, pauza po stranici)
;   Unos se pise odmah iza zadnjeg teksta, nema posebnog retka.
;   Kad stigne novi tekst, unos se makne i ponovno nacrta iza njega.
;   Pitanja i poruke nakratko prekriju red 15.
;   statusna traka (red 0) stalno je vidljiva samo u imeniku;
;   u vezi je tipka LIST pokazuje i skriva, a uz nju je tekst u
;   redovima 1-15
;
; PROTOKOL (19200 8N1)
;   Galaksija uvijek pita, Wemos samo odgovara:
;     FF D7 tip br duljina podaci[duljina] s1 s2
;     s1 = 5Ah + zbroj bajtova, s2 = zbroj medjuvrijednosti s1
;   Isti "br" znaci ponovljen upit: Wemos ponavlja isti odgovor,
;   pa se nista ne gubi i nista ne dolazi dvaput.
;   Kad Wemos ima nesto novo, "zvoni" nizom nula. Prekidna
;   rutina ROM-a to biljezi u RxFLAG, a mi tada posaljemo upit.
;   Dok nema zvona, prekidi rade i slika je mirna.
; ============================================================

        ORG     2C3Ah

KEYB    EQU     2000h           ; matrica tipkovnice, bit 0 = 0: pritisnuta
K_ENT   EQU     30h
K_BRK   EQU     31h
K_RPT   EQU     32h
K_DEL   EQU     33h
K_LST   EQU     34h
SHIFT   EQU     2035h
RXBIT   EQU     203Ah           ; bit 0 = serijski ulaz
LATCH   EQU     203Fh           ; bit 7 = serijski izlaz
RXFLAG  EQU     2BB5h           ; prekidna rutina brise bit 0 kad je ulaz nizak
CURPOS  EQU     2A68h           ; ROM: polozaj kursora

VIDEO   EQU     2800h
TXTROW  EQU     15              ; zadnji red teksta
STATROW EQU     VIDEO           ; statusna traka
LASTROW EQU     VIDEO+TXTROW*32
INROW   EQU     VIDEO+15*32     ; red za poruke
MENUROW EQU     VIDEO+14*32
BLOCK   EQU     0BFh            ; puni svijetli kvadrat (2x3 tocke)

MAXPAY  EQU     66              ; najveci korisni dio odgovora
MAXIN   EQU     62              ; najdulji unos

; kodovi tipki koji nisu znakovi
C_CR    EQU     13
C_BS    EQU     8
C_UP    EQU     1
C_BRK   EQU     3
C_DEL   EQU     4
C_DN    EQU     2
C_PU    EQU     5               ; SHIFT + strelica gore
C_PD    EQU     6               ; SHIFT + strelica dolje
C_RT    EQU     7

; spremnik procitanog teksta (prosirena memorija)
HIST    EQU     5000h           ; 512 redova po 32 znaka, do 8FFF
SAVESCR EQU     9000h           ; ekran dok se cita unatrag
SAVEIN  EQU     9200h           ; red 15 ispod poruke
MSGBUF  EQU     9220h           ; poruka dok se pomice tekst

; ============================================================
START:
        PUSH    IX
        CALL    SPLASH          ; A = tipka koja je jos pritisnuta ili 0
        LD      (K1),A
        XOR     A
        LD      (K2),A
        LD      (KCUR),A
        LD      (CSTATE),A
        LD      (NOPAGE),A
        LD      (ERRSH),A
        LD      (INLEN),A
        LD      (OLDLEN),A
        INC     A
        LD      (RXFLAG),A
        EI

        LD      A,4
        LD      (CSTATE),A
        CALL    CLS
        LD      DE,M_FIND
        LD      HL,VIDEO+2*32
        CALL    PUTS

        ; javi se Wemosu klasicnim okvirom __TERM2__ i trazi INFO
        LD      B,8
HELLO:  PUSH    BC
        HALT
        CALL    SENDHELLO
        LD      B,3
HELW:   HALT
        DJNZ    HELW
        LD      A,'I'
        CALL    REQ0
        LD      A,1
        LD      (QUICK),A
        CALL    RPC
        LD      A,0
        LD      (QUICK),A
        POP     BC
        JR      NC,HELOK
        DJNZ    HELLO

        LD      DE,M_NOFW
        LD      HL,VIDEO+4*32
        CALL    PUTS
        CALL    WAITKEY
        JP      LEAVE

HELOK:  ; INFO: tekst s adresom Wemosa
        LD      HL,RXPAY
        LD      DE,INFO
        LD      A,(RXBUF+2)
        CP      31
        JR      C,HEL1
        LD      A,31
HEL1:   LD      C,A
        LD      B,0
        OR      A
        JR      Z,HEL2
        LDIR
HEL2:   XOR     A
        LD      (DE),A

        JP      DIRECT

; ============================================================
; NASLOVNA SLIKA (pseudo hi-res, 64 x 192 tocke)
;   Prikazna rutina: Tomaz Solc, 2009; obrada: A. Miladinovic.
;   Slika mora biti na 3800-3FFF, gdje lezi i kraj ovog programa.
;   Zato taj dio dok slika traje ceka na 6000, a kod za sliku
;   mora ostati ispod 3800.
; ============================================================
PIC     EQU     3800h
PICSAVE EQU     6000h
PICTMP  EQU     6800h
HPOS    EQU     2BA8h           ; ROM: vodoravni polozaj slike
PICHPOS EQU     35              ; polozaj za hi-res

SPLASH: DI
        LD      HL,LOGO
        LD      DE,PICTMP
        LD      BC,800h
        LDIR
        LD      HL,PIC
        LD      DE,PICSAVE
        LD      BC,800h
        LDIR
        LD      HL,PICTMP
        LD      DE,PIC
        LD      BC,800h
        LDIR
        LD      A,(HPOS)
        PUSH    AF
        LD      A,PICHPOS
        LD      (HPOS),A
        LD      HL,2800h        ; tablica vektora: svi vode na 2929h
        LD      DE,2801h
        LD      BC,100h
        LD      (HL),29h
        LDIR
        LD      A,0C3h
        LD      (2929h),A
        LD      HL,HIRISR
        LD      (292Ah),HL
        LD      A,28h
        LD      I,A
        IM      2
        EI

        LD      BC,0C800h       ; B = 200 slika (4 s), C = 1: sve pusteno
SPL1:   HALT
        LD      HL,KEYB+K_LST
SPL2:   BIT     0,(HL)
        JR      Z,SPL3
        DEC     L
        JR      NZ,SPL2
        LD      C,1             ; L = 0: nijedna tipka
        JR      SPL4
SPL3:   BIT     0,C
        JR      NZ,SPL5         ; nova tipka: dalje
SPL4:   DJNZ    SPL1
SPL5:   DI
        IM      1
        LD      B,L
        POP     AF
        LD      (HPOS),A
        PUSH    BC
        LD      HL,PICSAVE
        LD      DE,PIC
        LD      BC,800h
        LDIR
        LD      HL,VIDEO        ; tablica vektora ne smije bljesnuti
        LD      BC,512
        CALL    BLANK
        POP     BC
        LD      A,B
        RET

; Ispod je svaki T vazan: ne mijenjati redoslijed naredbi.
HIRISR: PUSH    AF
        PUSH    BC
        PUSH    DE
        PUSH    HL
        LD      B,0Ah
HIR1:   NOP
        NOP
        LD      A,I
        LD      A,0Ah
HIR2:   DEC     A
        JR      NZ,HIR2
        DJNZ    HIR1
        NOP
        LD      A,(HPOS)
        SUB     3
        RRA
        JR      C,HIR3
HIR3:   DEC     A
        JR      NZ,HIR3
        LD      HL,2038h
        LD      DE,PIC+7Fh
        LD      A,D
        LD      I,A
isr_scanline_loop:
        ld b,08Ch
        ld c,080h
        ld a,e
        ld r,a
        ld (hl),b
        DS      31,0            ; NOP
        ld (hl),c
        ld a,000h
        ld a,000h
        DS      5,0            ; NOP
        ld b,098h
        ld a,e
        ld r,a
        ld (hl),b
        DS      31,0            ; NOP
        ld (hl),c
        ld a,000h
        ld a,000h
        DS      5,0            ; NOP
        ld b,0B0h
        ld a,e
        ld r,a
        ld (hl),b
        or a
        ld a,e
        rla
        inc a
        inc a
        rra
        ld e,a
        xor a
        ld b,a
        scf
        rra
        rra
        rra
        add a,e
        ld e,a
        ld a,b
        adc a,d
        ld d,a
        ld a,e
        rla
        dec a
        rra
        ld e,a
        or a
        ld a,h
        rla
        ld b,a
        rla
        nop
        nop
        nop
        ld (hl),a
        ld a,d
        ld i,a
        and b
        jp z,isr_scanline_loop
        ld a,28h
        ld i,a
        pop hl
        pop de
        pop bc
        pop af
        ei
        reti
HIREND:

; ============================================================
; IMENIK
; ============================================================
DIRECT: CALL    HOMEBAR
        LD      DE,INFO
        LD      HL,VIDEO+32+1
        CALL    PUTS

        XOR     A
        LD      (DIRCNT),A
        LD      HL,VIDEO+3*32+1
        LD      (DIRPOS),HL
DIRNX:  LD      A,'L'
        CALL    REQ0
        LD      A,(DIRCNT)
        LD      (TXPAY),A
        LD      A,1
        LD      (TXBUF+2),A
        CALL    RPC
        JP      C,LEAVE         ; BRK dok Wemos ne odgovara
        LD      A,(RXBUF+2)
        OR      A
        JR      Z,DIRKEY        ; kraj popisa
        CALL    RXTERM
        LD      HL,(DIRPOS)
        LD      A,(DIRCNT)
        INC     A
        LD      (DIRCNT),A
        ADD     A,'0'
        LD      (HL),A
        INC     HL
        INC     HL
        LD      DE,RXPAY
        CALL    PUTS
        LD      HL,(DIRPOS)
        LD      DE,32
        ADD     HL,DE
        LD      (DIRPOS),HL
        LD      A,(DIRCNT)
        CP      9
        JR      C,DIRNX

DIRKEY: LD      DE,M_DIR1
        LD      HL,VIDEO+13*32
        CALL    PUTS
        LD      DE,M_DIR2
        LD      HL,INROW
        CALL    LINE32
DIRK1:  CALL    WAITKEY
        CP      'I'
        JP      Z,QUIT
        CP      C_BRK
        JP      Z,QUIT
        CP      'U'
        JR      Z,MANUAL
        CP      'O'
        JP      Z,DIRECT
        SUB     '1'
        JR      C,DIRK1
        LD      C,A
        LD      A,(DIRCNT)
        LD      B,A
        LD      A,C
        CP      B
        JR      NC,DIRK1
        PUSH    AF

        ; ime s ekrana u statusni redak
        LD      L,A
        LD      H,0
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        LD      DE,VIDEO+3*32+3
        ADD     HL,DE
        CALL    SETNAME

        LD      A,'K'
        CALL    REQ0
        POP     AF
        LD      (TXPAY),A
        LD      A,1
        LD      (TXBUF+2),A
        JR      DIAL

; ---- rucni upis adrese -------------------------------------
MANUAL: CALL    CLS
        LD      DE,M_ADR
        LD      HL,VIDEO+2*32
        CALL    PUTS
        XOR     A
        LD      (INLEN),A
        CALL    DRFLD
MAN1:   CALL    WAITKEY
        CP      C_BRK
        JP      Z,DIRECT
        CP      C_CR
        JR      Z,MAN2
        CALL    EDIT
        CALL    DRFLD
        JR      MAN1
MAN2:   LD      A,(INLEN)
        OR      A
        JP      Z,DIRECT
        CALL    INTERM
        LD      HL,INBUF
        CALL    SETNAME
        LD      A,'C'
        CALL    INTOTX

; ---- biranje -----------------------------------------------
DIAL:   LD      HL,0
        LD      (HCNT),HL       ; nova veza, prazan spremnik
        LD      HL,TXBUF        ; zapamti upit za ponovno spajanje
        LD      DE,LASTRQ
        LD      BC,MAXIN+7
        LDIR
DIALGO: CALL    RPC
        JP      C,DIRECT
        LD      A,(FS)
        OR      A
        JR      Z,DIAL1
        LD      A,(BARSV)       ; vrati traku kakva je bila
        LD      (BAR),A
DIAL1:  CALL    CLSALL
        XOR     A
        LD      (FS),A
        LD      (FSARG),A
        LD      (INSV),A
        LD      (INDRN),A
        LD      (CURSH),A
        LD      (COL),A
        LD      (NLP),A
        LD      (INLEN),A
        LD      (NEWS),A
        LD      (CHAT),A
        LD      (CHATPOS),A
        CALL    NEWPAGE
        LD      A,1
        LD      (CSTATE),A
        LD      A,(BAR)
        LD      (ROW),A
        CALL    STATUS
        LD      DE,M_DIAL       ; vidi se i bez trake
        CALL    INMSG

; ============================================================
; GLAVNA PETLJA
; ============================================================
MAIN:   EI
        HALT                    ; jednom po slici
        CALL    KEYS
        OR      A
        CALL    NZ,ONKEY
        LD      A,(ACTION)      ; 1 = imenik, 2 = izlaz, 3 = spoji opet
        OR      A
        JR      NZ,DOACT

        ; ima li zvona?
        LD      A,(NEWS)
        OR      A
        JR      NZ,MPOLL
        LD      A,(RXFLAG)
        RRCA
        JR      NC,MPOLL
        LD      A,(RXBIT)
        RRCA
        JR      C,MAIN

MPOLL:  LD      A,'P'
        CALL    REQ0
        CALL    RPC
        JR      C,MAIN
        CALL    TAKE
        JR      MAIN

DOACT:  LD      B,A
        XOR     A
        LD      (ACTION),A
        DEC     B
        JP      Z,DIRECT
        DEC     B
        JR      Z,QUIT

        ; 3 = spoji se opet na isti BBS; procitani tekst ostaje
        CALL    MSGOFF
        CALL    CUROFF
        CALL    INERASE
        CALL    HSCREEN
        LD      HL,LASTRQ
        LD      DE,TXBUF
        LD      BC,MAXIN+7
        LDIR
        JP      DIALGO

QUIT:   LD      A,'Q'           ; Wemos se vraca na OLD# i SAVE#
        CALL    REQ0
        LD      A,1
        LD      (QUICK),A
        CALL    RPC
        XOR     A
        LD      (QUICK),A

LEAVE:  LD      B,100           ; pusti tipku, da ne udje u BASIC (do 2 s)
LV1:    PUSH    BC
        EI
        HALT
        CALL    KEYS
        POP     BC
        LD      A,(K1)
        LD      HL,K2
        OR      (HL)
        JR      Z,LV2
        DJNZ    LV1
LV2:    CALL    CLS
        LD      HL,VIDEO
        LD      (CURPOS),HL
        LD      A,1
        LD      (RXFLAG),A
        POP     IX
        LD      HL,0
        EI
        RET                     ; natrag u BASIC

; ============================================================
; TAKE: obradi odgovor na P ili S
;   podaci: stanje, zastavice (bit 0 = ima jos), tekst
; ============================================================
TAKE:   LD      A,(RXPAY+1)
        LD      B,A
        AND     1
        LD      (NEWS),A
        LD      A,B             ; bit 1: u racunalu je EPROM s malim slovima
        RRCA
        AND     1
        LD      HL,CASE
        CP      (HL)
        JR      Z,TK0
        LD      (HL),A
        LD      (LOWER),A       ; tada se i pise malim slovima
TK0:    LD      A,B             ; bit 2: ovaj BBS pocinje s tipkama odmah
        RRCA
        RRCA
        AND     1
        LD      (KEYDEF),A
        LD      A,(RXPAY)
        CP      2
        CALL    Z,NEWSTATE      ; "spojeno" prije teksta
        LD      A,(RXBUF+2)
        SUB     2
        JR      C,TK2
        JR      Z,TK2
        LD      B,A
        LD      HL,RXPAY+2
        PUSH    HL
        PUSH    BC
        CALL    CUROFF
        CALL    INERASE         ; unos ce se nacrtati iza novog teksta
        POP     BC
        POP     HL
TK1:    LD      A,(HL)
        INC     HL
        PUSH    HL
        PUSH    BC
        CALL    PUTC
        POP     BC
        POP     HL
        DJNZ    TK1
        CALL    CURON
TK2:    LD      A,(NEWS)
        OR      A
        RET     NZ
        LD      A,(INDRN)
        OR      A
        CALL    Z,DRAWIN
        LD      A,(RXPAY)

NEWSTATE:
        LD      B,A
        LD      A,(CSTATE)
        CP      B
        RET     Z
        LD      A,B
        LD      (CSTATE),A
        CALL    STATUS
        LD      A,(CSTATE)
        CP      2
        JR      NZ,NS0
        LD      A,(KEYDEF)      ; nova veza: postavka tog BBS-a
        LD      (KEYMODE),A
        JP      DRAWIN
NS0:    CP      1
        RET     Z
        LD      DE,M_LOST       ; 0 = veza prekinuta
        OR      A
        JR      Z,NS1
        LD      DE,M_FAIL       ; 3 = spajanje nije uspjelo
NS1:    PUSH    DE
        CALL    MSGOFF
        CALL    INERASE
        POP     DE
NS2:    PUSH    DE              ; samo R i BRK: tko upravo pise,
        CALL    PROMPT          ; ne smije slucajno izgubiti ekran
        POP     DE
        LD      B,3
        CP      'R'
        JR      Z,NS3
        CP      C_BRK
        JR      NZ,NS2
        LD      B,1
NS3:    LD      A,B
        LD      (ACTION),A
        RET

; ============================================================
; ONKEY: tipka A u terminalu
; ============================================================
ONKEY:  CP      C_BRK
        JP      Z,MENU
        CP      C_UP
        JR      Z,OKVIEW
        CP      C_PU
        JR      Z,OKVIEW
        LD      B,A
        LD      A,(FS)          ; puni ekran: tipke idu ravno na BBS
        OR      A
        LD      A,B
        JP      NZ,ONEKEY
        CP      C_RT
        JR      Z,RECALL
        LD      A,(KEYMODE)
        OR      A
        LD      A,B
        JR      NZ,ONEKEY
        CP      C_CR
        JR      Z,SENDLN
        CALL    EDIT
        JP      DRAWIN

OKVIEW: CALL    VIEW            ; vraca tipku kojom je citanje zavrseno
        OR      A
        RET     Z
        JP      ONKEY

RECALL: LD      A,(OLDLEN)      ; strelica desno: ponovi zadnji redak
        LD      (INLEN),A
        OR      A
        RET     Z
        LD      C,A
        LD      B,0
        LD      HL,OLDBUF
        LD      DE,INBUF
        LDIR
        JP      DRAWIN

ONEKEY: ; nacin TIPKE i puni ekran: svaki pritisak odmah na BBS
        CP      C_BS            ; strelica lijevo i DEL brisu jedan znak
        JR      Z,OKEY0
        CP      C_DEL
        JR      NZ,OKEYA
OKEY0:  LD      A,(FS)
        OR      A
        LD      A,C_BS
        JR      Z,OKEY2
        LD      A,7Fh           ; OutSoftware: 1D ne radi u IRC-u i Chat64
        JR      OKEY2
OKEYA:
        CP      20h
        JR      NC,OKEY1
        CP      C_CR
        JR      Z,OKEY1
        CP      C_BS
        RET     NZ
OKEY1:  CALL    MAPCASE
OKEY2:
        LD      (INBUF),A
        LD      A,1
        LD      (INLEN),A
        JR      SENDIT

SENDLN: LD      A,(CSTATE)
        CP      2
        RET     NZ
        LD      A,(INLEN)
        LD      (OLDLEN),A
        LD      C,A
        LD      B,0
        OR      A
        JR      Z,SL1
        LD      HL,INBUF
        LD      DE,OLDBUF
        LDIR
SL1:    LD      A,(INLEN)       ; dodaj CR
        LD      E,A
        LD      D,0
        LD      HL,INBUF
        ADD     HL,DE
        LD      (HL),C_CR
        INC     A
        LD      (INLEN),A

SENDIT: LD      A,(CSTATE)
        CP      2
        JR      NZ,SI9
        CALL    NEWPAGE
        LD      A,'S'
        CALL    INTOTX
SENDX:  CALL    RPC
        JR      C,SI9
        LD      A,(FS)          ; u punom ekranu ispisuje samo BBS
        OR      A
        JR      NZ,SI2
        LD      A,(ECHO)
        OR      A
        JR      Z,SI2
        CALL    INERASE
        LD      A,(INLEN)
        LD      B,A
        LD      HL,INBUF
SI1:    LD      A,(HL)
        INC     HL
        CALL    DISP
   PUSH    HL
        PUSH    BC
        CALL    PUTC
        POP     BC
        POP     HL
        DJNZ    SI1
        XOR     A
        LD      (INLEN),A
        CALL    DRAWIN
SI2:    XOR     A               ; poslano ostaje vidljivo dok ne stigne jeka
        LD      (INLEN),A
        JP      TAKE
SI9:    XOR     A
        LD      (INLEN),A
        JP      DRAWIN

; INTOTX: upit tipa A s INBUF kao podacima
INTOTX: CALL    REQ0
        LD      A,(INLEN)
        LD      (TXBUF+2),A
        OR      A
        RET     Z
        LD      C,A
        LD      B,0
        LD      HL,INBUF
        LD      DE,TXPAY
        LDIR
        RET

; ============================================================
; EDIT: znak A u redak za unos
; ============================================================
EDIT:   CP      C_BS
        JR      Z,ED_BS
        CP      C_DEL
        JR      Z,ED_CLR
        CP      20h
        RET     C
        CALL    MAPCASE
        LD      C,A
        LD      A,(INLEN)
        CP      MAXIN
        RET     NC
        LD      E,A
        LD      D,0
        LD      HL,INBUF
        ADD     HL,DE
        LD      (HL),C
        INC     A
        LD      (INLEN),A
        RET
ED_BS:  LD      A,(INLEN)
        OR      A
        RET     Z
        DEC     A
        LD      (INLEN),A
        RET
ED_CLR: XOR     A
        LD      (INLEN),A
        RET

; MAPCASE: u nacinu malih slova A-Z -> a-z (uz SHIFT ostaju velika)
MAPCASE:
        LD      B,A
        LD      A,(LOWER)
        OR      A
        LD      A,B
        RET     Z
        CP      'A'
        RET     C
        CP      'Z'+1
        RET     NC
        LD      HL,SHIFT
        BIT     0,(HL)
        RET     Z
        ADD     A,20h
        RET

; DISP: kod upisanog znaka -> znak na ekranu; cuva BC, DE i HL
;   bez EPROM-a s malim slovima sve se vidi kao velika slova
DISP:   CP      '@'
        RET     C
        PUSH    HL
        LD      HL,CASE
        BIT     0,(HL)
        POP     HL
        JR      Z,DSP1
        CP      '@'
        RET     NZ
        LD      A,0C8h          ; pravi znak @
        RET
DSP1:   CP      61h
        RET     C
        CP      0C0h
        JR      C,DSP2
        AND     7Fh             ; DB-DE: domaca slova
        CP      42h
        RET     NC
        LD      A,'D'           ; C0, C1: slovo dj
        RET
DSP2:   SUB     20h
        RET

; UPPER: a-z -> A-Z, ostalo isto
UPPER:  CP      61h
        RET     C
        CP      7Bh
        RET     NC
        SUB     20h
        RET

; INTERM: nula na kraj INBUF
INTERM: LD      A,(INLEN)
        LD      E,A
        LD      D,0
        LD      HL,INBUF
        ADD     HL,DE
        LD      (HL),D
        RET

; ------------------------------------------------------------
; UNOS IZA TEKSTA
;   DRAWIN  nacrta unos i kursor odmah iza zadnjeg teksta
;   INERASE makne ih prije ispisa novog teksta
;   MSGOFF  vrati red 15 koji je prekrila poruka
; ------------------------------------------------------------
DRAWIN: CALL    MSGOFF
        LD      A,(FS)          ; u punom ekranu unos crta BBS
        OR      A
        RET     NZ
        CALL    INERASE
DRI0:   LD      A,(ROW)
        LD      B,A
        LD      A,(NLP)         ; ceka li novi red?
        OR      A
        JR      NZ,DRI1
        LD      A,(COL)
        CP      32
        JR      C,DRI2
DRI1:   INC     B
        XOR     A
DRI2:   LD      C,A
        LD      A,B
        CALL    ROWADR
        LD      B,0
        ADD     HL,BC           ; HL = mjesto prvog znaka
        PUSH    HL
        LD      A,(INLEN)
        LD      C,A
        ADD     HL,BC
        LD      A,H
        CP      2Ah
        POP     HL
        JR      C,DRI3
        LD      A,(INLEN)
        OR      A
        CALL    Z,PAGECHK       ; prvo daj procitati gornji red
        CALL    SCRLUP          ; nema mjesta: tekst ide red gore
        LD      HL,ROW
        DEC     (HL)
        JR      DRI0
DRI3:   LD      (INADR),HL
        LD      A,(INLEN)
        LD      B,A
        INC     A
        LD      (INDRN),A       ; koliko polja zauzima, s kursorom
        LD      DE,INBUF
        LD      A,B
        OR      A
        JR      Z,DRI6
DRI4:   LD      A,(DE)
        INC     DE
        CALL    DISP
   LD      (HL),A
        INC     HL
        DJNZ    DRI4
DRI6:   LD      (HL),'_'
        LD      (CURAD),HL
        LD      A,' '
        LD      (CURCH),A
        JP      BLON

INERASE:
        LD      A,(INDRN)
        OR      A
        RET     Z
        LD      C,A
        LD      B,0
        XOR     A
        LD      (INDRN),A
        LD      (BLACT),A
        LD      HL,(INADR)
        JP      BLANK

MSGOFF: LD      A,(INSV)
        OR      A
        RET     Z
        XOR     A
        LD      (INSV),A
        LD      HL,SAVEIN
        LD      DE,INROW
        LD      BC,32
        LDIR
        LD      A,(INDRN)       ; kursor opet trepti ako je na ekranu
        LD      HL,CURSH
        OR      (HL)
        RET     Z
        LD      HL,(CURAD)
        LD      (HL),'_'
        JP      BLON

; DRFLD: polje za upis adrese u zadnjem redu (zadnjih 30 znakova)
DRFLD:  LD      HL,INROW
        LD      (HL),'>'
        INC     HL
        LD      A,(INLEN)
        LD      B,A
        LD      DE,INBUF
        SUB     30
        JR      C,DI1
        LD      B,30
        ADD     A,E
        LD      E,A
        JR      NC,DI1
        INC     D
DI1:    LD      A,B
        OR      A
        JR      Z,DI3
DI2:    LD      A,(DE)
        INC     DE
        CALL    DISP
   LD      (HL),A
        INC     HL
        DJNZ    DI2
DI3:    LD      (HL),'_'
        LD      (CURAD),HL
        LD      A,' '
        LD      (CURCH),A
        CALL    BLON
DI4:    INC     HL
        LD      A,H
        CP      2Ah
        RET     Z
        LD      (HL),' '
        JR      DI4

; ============================================================
; IZBORNIK (BRK)
; ============================================================
MENU:   LD      A,1             ; dok je izbornik otvoren, traka se ne mijenja
        LD      (BARLCK),A
        LD      HL,MENUROW      ; red 14 sacuvaj ispod izbornika
        LD      DE,WORDBUF
        LD      BC,32
        LDIR
MENU2:  LD      DE,M_MENU1
        LD      HL,MENUROW
        CALL    LINE32
        LD      DE,M_MENU2
        CALL    INMSG
        LD      A,(LOWER)
        LD      HL,INROW+8
        LD      B,'V'
        LD      C,'M'
        CALL    MNFLAG
        LD      A,(ECHO)
        LD      HL,INROW+17
        LD      B,'-'
        LD      C,'+'
        CALL    MNFLAG
        LD      A,(KEYMODE)
        LD      HL,INROW+28
        CALL    MNFLAG
MN1:    CALL    WAITKEY
        CP      'S'
        LD      HL,LOWER
        JR      Z,MNTOG
        CP      'E'
        LD      HL,ECHO
        JR      Z,MNTOG
        CP      'T'
        LD      HL,KEYMODE
        JR      Z,MNTOG
        CP      'P'
        JR      Z,MNHANG
        CP      'I'
        JR      Z,MNQUIT
        CP      'B'
        JP      Z,MNLIST
        CP      '1'
        JR      C,MN2
        CP      '9'+1
        JP      C,MNQCK
MN2:    CP      'N'
        JR      Z,MNBACK
        CP      C_CR
        JR      Z,MNBACK
        CP      C_BRK
        JR      NZ,MN1
MNBACK: XOR     A
        LD      (BARLCK),A
        LD      HL,WORDBUF
        LD      DE,MENUROW
        LD      BC,32
        LDIR
        JP      DRAWIN
MNTOG:  LD      A,(HL)
        XOR     1
        LD      (HL),A
        JP      MENU2
MNHANG: XOR     A
        LD      (BARLCK),A
        LD      A,'H'
        CALL    REQ0
        CALL    RPC
        LD      A,1
        LD      (ACTION),A
        RET
MNQUIT: LD      A,2
        LD      (ACTION),A
        RET
MNQCK:  PUSH    AF
        CALL    MNBACK
        POP     AF
        SUB     '1'
        JP      QSEND
MNLIST: CALL    MNBACK

; ============================================================
; BRZI TEKSTOVI (upisuju se na web stranici, cuva ih Wemos)
;   BRK pa 1-9 odmah salje tekst, BRK pa B pokaze popis
;   upit G n = tekst za ekran, V n [unos] = posalji unos + tekst
; ============================================================
QLIST:  LD      A,1
        LD      (BARLCK),A
        LD      DE,M_QKEY
        CALL    INMSG
        LD      HL,VIDEO
        LD      DE,SAVESCR
        LD      BC,15*32
        LDIR
        LD      HL,VIDEO
        LD      BC,15*32
        CALL    BLANK
        LD      DE,M_QTIT
        LD      HL,VIDEO+32+1
        CALL    PUTS
        XOR     A
        LD      (QKN),A
        LD      (QKCNT),A
QL1:    LD      A,(QKN)
        CALL    QGET
        JP      C,QCLOSE
        LD      A,(RXBUF+2)
        OR      A
        JR      Z,QL2           ; prazno mjesto
        CALL    RXTERM
        XOR     A
        LD      (RXPAY+29),A    ; ostatak reda
        INC     A
        LD      (QKCNT),A
        LD      A,(QKN)
        ADD     A,3
        CALL    ROWADR
        INC     HL
        LD      A,(QKN)
        ADD     A,'1'
        LD      (HL),A
        INC     HL
        INC     HL
        LD      DE,RXPAY
        CALL    PUTS
QL2:    LD      HL,QKN
        INC     (HL)
        LD      A,(HL)
        CP      9
        JR      C,QL1
        LD      A,(QKCNT)
        OR      A
        JR      NZ,QL3
        LD      DE,M_QNO        ; nema nijednog: gdje se upisuju
        LD      HL,VIDEO+3*32
        CALL    PUTS
        LD      DE,INFO
        LD      HL,VIDEO+7*32+1
        CALL    PUTS
QL3:    LD      DE,M_QKEY
        CALL    INMSG
QL4:    CALL    WAITKEY
        CP      C_BRK
        JR      Z,QCLOSE
        CP      C_CR
        JR      Z,QCLOSE
        SUB     '1'
        CP      9
        JR      NC,QL4
        PUSH    AF
        CALL    QCLOSE
        POP     AF

; QSEND: posalji brzi tekst A (0-8), iza onoga sto je vec upisano
QSEND:  LD      (QKN),A
        CALL    QGET
        RET     C
        LD      A,(RXBUF+2)
        OR      A
        JP      Z,QLIST         ; prazno mjesto: pokazi popis
        LD      A,(CSTATE)
        CP      2
        RET     NZ
        LD      A,'V'
        CALL    REQ0
        LD      A,(QKN)
        LD      (TXPAY),A
        LD      A,(INLEN)
        LD      C,A
        LD      B,0
        INC     A
        LD      (TXBUF+2),A
        LD      HL,INBUF
        LD      DE,TXPAY+1
        DEC     A
        JR      Z,QS1
        LDIR
QS1:    LD      A,(INLEN)       ; na ekranu: unos i tekst, najvise MAXIN
        LD      E,A
        LD      D,0
        LD      A,MAXIN
        SUB     E
        LD      HL,RXBUF+2
        CP      (HL)
        JR      C,QS2
        LD      A,(HL)
QS2:    LD      HL,INBUF
        ADD     HL,DE
        EX      DE,HL
        LD      HL,RXPAY
        LD      C,A
        LD      B,0
        OR      A
        JR      Z,QS3
        LDIR
QS3:    LD      HL,INLEN
        ADD     A,(HL)
        LD      (HL),A
        CALL    DRAWIN
        CALL    INTERM          ; HL = iza zadnjeg znaka
        LD      (HL),C_CR
        LD      HL,INLEN
        INC     (HL)
        CALL    NEWPAGE
        JP      SENDX

QCLOSE: LD      HL,SAVESCR
        LD      DE,VIDEO
        LD      BC,15*32
        LDIR
        XOR     A
        LD      (BARLCK),A
        JP      DRAWIN

QGET:   PUSH    AF
        LD      A,'G'
        CALL    REQ0
        POP     AF
        LD      (TXPAY),A
        LD      A,1
        LD      (TXBUF+2),A
        JP      RPC

MNFLAG: OR      A
        LD      (HL),B
        RET     Z
        LD      (HL),C
        RET

; ============================================================
; STATUSNI REDAK
; ============================================================
; Galaksija nema inverzne znakove: traka je od punih kvadrata,
; a tekst stoji u tamnim otvorima.
STATUS: LD      A,(BAR)
        OR      A
        RET     Z               ; traka je skrivena
DRAWBAR:
        LD      HL,STATROW
        LD      B,32
ST1:    LD      (HL),BLOCK
        INC     HL
        DJNZ    ST1
        LD      DE,NAME
        LD      HL,STATROW+1
        LD      (HL),' '
        INC     HL
        CALL    PUTS
        LD      (HL),' '
        LD      A,(CSTATE)
        LD      DE,M_CONN
        CP      1
        JR      Z,ST2
        LD      DE,M_ONL
        CP      2
        JR      Z,ST2
        LD      DE,M_IDLE
        CP      4
        JR      Z,ST2
        LD      DE,M_OFFL
ST2:    LD      HL,STATROW+21
        JP      PUTS

; HOMEBAR: prazan ekran s nazivom programa u traci
HOMEBAR:
        LD      HL,M_TITLE
        CALL    SETNAME
        XOR     A
        LD      (BLACT),A
        LD      (INDRN),A
        LD      (INSV),A
        LD      A,4             ; 4 = imenik
        LD      (CSTATE),A
        CALL    DRAWBAR         ; u imeniku uvijek, bez obzira na BAR
        LD      HL,VIDEO+32
        LD      BC,512-32
        JP      BLANK

; CLSALL: osvjezi traku pa obrisi sve ispod nje
CLSALL: CALL    STATUS
        LD      A,(BAR)
        CALL    ROWADR
        LD      BC,512
        OR      A
        JP      Z,BLANK
        LD      BC,512-32
        JP      BLANK

; ROWADR: HL = pocetak reda A; cuva A i BC
ROWADR: LD      L,A
        LD      H,0
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        LD      DE,VIDEO
        ADD     HL,DE
        RET

; ------------------------------------------------------------
; BARTOG: tipka LIST, pokazi ili sakrij traku; vraca A = 0
;   Tekst se pomakne za jedan red. Ako je ekran pun, traka
;   prekrije najstariji red.
; ------------------------------------------------------------
BARTOG: LD      A,(FS)          ; puni ekran nema mjesta za traku
        OR      A
        LD      A,0
        RET     NZ
        LD      A,(CSTATE)      ; samo u vezi, ne u imeniku
        CP      4
        LD      A,0
        RET     Z
        LD      A,(BARLCK)
        OR      A
        LD      A,0
        RET     NZ
        LD      A,(INSV)        ; poruka u redu 15: nakratko vrati tekst
        PUSH    AF
        OR      A
        JR      Z,BTG1
        LD      HL,INROW
        LD      DE,MSGBUF
        LD      BC,32
        LDIR
        LD      HL,SAVEIN
        LD      DE,INROW
        LD      BC,32
        LDIR
BTG1:   LD      A,(INDRN)
        PUSH    AF
        CALL    INERASE
        CALL    BTMOVE
        POP     AF
        OR      A
        CALL    NZ,DRAWIN
        POP     AF
        OR      A
        RET     Z
        LD      HL,INROW
        LD      DE,SAVEIN
        LD      BC,32
        LDIR
        LD      HL,MSGBUF
        LD      DE,INROW
        LD      BC,32
        LDIR
        XOR     A
        RET
BTMOVE: LD      A,(BAR)
        XOR     1
        LD      (BAR),A
        JR      Z,BTOFF
        LD      A,(ROW)
        CP      TXTROW
        JR      Z,BTFULL
        INC     A
        LD      (ROW),A
        LD      HL,LASTROW-1
        LD      DE,LASTROW+31
        LD      BC,TXTROW*32
        LDDR
        JR      BTON1
BTFULL: LD      HL,VIDEO        ; pun ekran: najstariji red u spremnik
        CALL    HPUSH
BTON1:  CALL    STATUS
        XOR     A
        RET
BTOFF:  LD      HL,ROW
        DEC     (HL)
        LD      HL,VIDEO+32
        LD      DE,VIDEO
        LD      BC,TXTROW*32
        LDIR
        LD      HL,LASTROW
        LD      BC,32
        CALL    BLANK
        XOR     A
        RET

; ime (HL, do dva razmaka ili nule, najvise 18 znakova) u NAME
SETNAME:
        LD      DE,NAME
        LD      B,18
SN1:    LD      A,(HL)
        OR      A
        JR      Z,SN3
        CP      61h
        JR      C,SN0
        SUB     20h
SN0:    LD      (DE),A
        CP      ' '
        JR      NZ,SN2
        INC     HL
        LD      A,(HL)
        DEC     HL
        CP      ' '
        JR      Z,SN3
SN2:    INC     HL
        INC     DE
        DJNZ    SN1
SN3:    XOR     A
        LD      (DE),A
        RET

; ============================================================
; ISPIS TEKSTA
;   NLP: 0 = nista, 1 = ceka novi red, 2 = novi red od prelamanja
; ============================================================
PUTC:   LD      C,A
        LD      A,(FS)
        OR      A
        JP      NZ,FSPUT
        LD      A,C
        CP      0Eh             ; Wemos: BBS crta puni ekran
        JP      Z,FSON
        CALL    CHATIN
        CP      20h
        JR      C,PCTRL
        LD      C,A
        LD      A,(NLP)
        OR      A
        JR      Z,PC1
        CP      2
        JR      NZ,PC0
        LD      A,C
        CP      ' '             ; razmaci na mjestu prelamanja otpadaju
        RET     Z
PC0:    PUSH    BC
        CALL    NEWLINE
        POP     BC
        XOR     A
        LD      (NLP),A
PC1:    LD      A,(COL)
        CP      32
        JR      C,PC2
        LD      A,C
        CP      ' '
        JR      NZ,PCWRAP
        LD      A,2
        LD      (NLP),A
        RET
PCWRAP: PUSH    BC
        CALL    WRAP
        POP     BC
PC2:    CALL    CELL
        LD      (HL),C
        LD      HL,COL
        INC     (HL)
        RET

PCTRL:  CP      13
        JR      Z,PCCR
        CP      12
        JR      Z,PCCLS
        CP      8
        RET     NZ
        LD      A,(NLP)         ; brisanje znaka
        OR      A
        RET     NZ
        LD      A,(COL)
        OR      A
        RET     Z
        DEC     A
        LD      (COL),A
        CALL    CELL
        LD      (HL),' '
        RET
PCCR:   LD      A,(NLP)
        CP      1
        CALL    Z,NEWLINE
        LD      A,1
        LD      (NLP),A
        RET
PCCLS:  CALL    CHATOUT
        CALL    HSCREEN         ; obrisani tekst ostaje za citanje unatrag
        LD      A,(BAR)
        LD      (ROW),A
        CALL    ROWADR
        LD      BC,TXTROW*32+32
        OR      A
        JR      Z,PCC1
        LD      BC,TXTROW*32
PCC1:   CALL    BLANK
        XOR     A
        LD      (COL),A
        LD      (NLP),A

NEWPAGE:
        XOR     A
        LD      (ROWCNT),A
        LD      (NOPAGE),A
        RET

; ------------------------------------------------------------
; RETROCAMPUS CHAT: bez pauze --JOS--, poruke samo teku
;   ulaz: BBS ispise "** BBS Chat 2.0 **"
;   izlaz: izbornik obrise ekran (naredba /cls u chatu to isto
;   cini, ali tada na pocetku zadnjeg reda stoji ":/CLS")
; ------------------------------------------------------------
CHATIN: LD      C,A             ; cuva A
        LD      A,(CHATPOS)
        LD      E,A
        LD      D,0
        LD      HL,M_CHAT
        ADD     HL,DE
        LD      A,C
        CALL    UPPER
        CP      (HL)
        JR      Z,CHI1
        LD      E,D             ; ne slaze se: ispocetka,
        LD      HL,M_CHAT       ; a ovaj znak mozda je vec prvi
        CP      (HL)
        JR      NZ,CHI2
CHI1:   INC     E
        INC     HL
        LD      A,(HL)
        OR      A
        JR      NZ,CHI2
        LD      E,A
        INC     A
        LD      (CHAT),A
CHI2:   LD      A,E
        LD      (CHATPOS),A
        LD      A,C
        RET

CHATOUT:
        LD      A,(CHAT)
        OR      A
        RET     Z
        LD      A,(COL)
        PUSH    AF
        LD      A,1
        LD      (COL),A
        CALL    CELL
        POP     AF
        LD      (COL),A
        LD      DE,M_CLS
CHO1:   LD      A,(HL)
        CALL    UPPER
        LD      C,A
        LD      A,(DE)
        OR      A
        RET     Z               ; bio je /cls: i dalje smo u chatu
        CP      C
        INC     HL
        INC     DE
        JR      Z,CHO1
        XOR     A
        LD      (CHAT),A
        RET

; HL = adresa polja (ROW,COL); cuva BC
CELL:   LD      A,(ROW)
        CALL    ROWADR
        LD      A,(COL)
        LD      E,A
        LD      D,0
        ADD     HL,DE
        RET

; WRAP: red je pun, zapocetu rijec prebaci u novi red
WRAP:   LD      A,31
        LD      (COL),A
        CALL    CELL
        LD      B,0             ; duljina repa
WR1:    LD      A,(HL)
        CP      ' '
        JR      Z,WR2
        INC     B
        DEC     HL
        LD      A,B
        CP      32
        JR      C,WR1
        JR      NEWLINE         ; jedna rijec preko cijelog reda
WR2:    LD      A,B
        OR      A
        JR      Z,NEWLINE
        INC     HL
        LD      C,B
        LD      B,0
        PUSH    BC
        PUSH    HL
        LD      DE,WORDBUF
        LDIR
        POP     HL
        POP     BC
        PUSH    BC
        CALL    BLANK
        CALL    NEWLINE
        CALL    CELL
        EX      DE,HL
        LD      HL,WORDBUF
        POP     BC
        LD      A,C
        LDIR
        LD      (COL),A
        RET

; NEWLINE: novi red, s pauzom kad se stranica napuni
NEWLINE:
        CALL    PAGECHK
NL1:    LD      HL,ROWCNT
        INC     (HL)
        XOR     A
        LD      (COL),A
        LD      A,(ROW)
        CP      TXTROW
        JR      Z,NL2
        INC     A
        LD      (ROW),A
        RET
NL2:
; SCRLUP: tekst red gore, gornji u spremnik
SCRLUP: LD      A,(BAR)
        CALL    ROWADR
        CALL    HPUSH           ; red koji odlazi s ekrana
        LD      A,(BAR)
        CALL    ROWADR
        EX      DE,HL
        LD      HL,32
        ADD     HL,DE
        LD      BC,TXTROW*32
        OR      A
        JR      Z,NL3
        LD      BC,TXTROW*32-32
NL3:    LDIR
        LD      HL,LASTROW
        LD      BC,32

; BLANK: BC razmaka od HL (BC > 0)
BLANK:  LD      (HL),' '
        INC     HL
        DEC     BC
        LD      A,B
        OR      C
        JR      NZ,BLANK
        RET

; PAGECHK: je li stranica puna? tada pricekaj tipku
PAGECHK:
        LD      A,(BAR)         ; stranica: 15 redova, 14 uz traku
        LD      B,A
        LD      A,(ROWCNT)
        ADD     A,B
        CP      TXTROW
        RET     C
        LD      A,(NOPAGE)
        LD      HL,CHAT
        OR      (HL)
        CALL    Z,MORE
        XOR     A
        LD      (ROWCNT),A
        RET

MORE:   LD      DE,M_MORE
        CALL    PROMPT
        CP      C_BRK
        JR      NZ,MO1
        LD      A,1
        LD      (NOPAGE),A
MO1:    JP      MSGOFF

; PROMPT: poruka DE u zadnji red i cekaj tipku; strelica gore
; i ovdje otvara citanje unatrag, pa se poruka vrati
PROMPT: PUSH    DE
        CALL    INMSG
        CALL    WAITKEY
        POP     DE
        CP      C_UP
        JR      Z,PRO1
        CP      C_PU
        RET     NZ
PRO1:   PUSH    DE
        CALL    VIEW
        POP     DE
        JR      PROMPT

; ============================================================
; CITANJE UNATRAG
;   Redovi koji odu s ekrana idu u kruzni spremnik HIST.
;   Dok se cita, ne saljemo upite, pa nove poruke cekaju u
;   Wemosu, a kad se on napuni, i kod posiljatelja.
; ============================================================
; HADR: redni broj HL (mod 512) -> adresa u spremniku; cuva DE, BC
HADR:   LD      A,H
        AND     1
        LD      H,A
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        LD      A,H
        ADD     A,HIST/256
        LD      H,A
        RET

; HPUSH: red s adrese HL u spremnik
HPUSH:  PUSH    HL
        LD      HL,(HHEAD)
        CALL    HADR
        EX      DE,HL
        POP     HL
        LD      BC,32
        LDIR
        LD      HL,(HHEAD)
        INC     HL
        LD      A,H
        AND     1
        LD      H,A
        LD      (HHEAD),HL
        LD      HL,(HCNT)
        BIT     1,H             ; vec ih je 512
        RET     NZ
        INC     HL
        LD      (HCNT),HL
        RET

; HSCREEN: ispisane redove s ekrana u spremnik
HSCREEN:
        LD      A,(BAR)
        LD      B,A
        LD      A,(ROW)
        SUB     B
        LD      C,A             ; broj redova - 1
        LD      A,(COL)
        OR      C
        RET     Z               ; prazan ekran
        LD      A,B
HS1:    PUSH    AF
        CALL    ROWADR
        CALL    HPUSH
        POP     AF
        LD      HL,ROW
        CP      (HL)
        RET     Z
        INC     A
        JR      HS1

; VIEW: citanje unatrag; ulaz A = C_UP ili C_PU
;   izlaz A = znak koji je zavrsio citanje, 0 = nista
VIEW:   LD      C,A
        LD      HL,(HCNT)
        LD      A,H
        OR      L
        RET     Z
        LD      A,1
        LD      (BARLCK),A
        PUSH    BC
        LD      HL,VIDEO
        LD      DE,SAVESCR
        LD      BC,15*32
        LDIR
        POP     BC
        LD      HL,0
        LD      (VOFF),HL
        LD      A,C
        JR      VW2
VW1:    CALL    WAITKEY
VW2:    LD      BC,1
        CP      C_UP
        JR      Z,VWUP
        CP      C_DN
        JR      Z,VWDN
        LD      C,TXTROW-1
        CP      C_PU
        JR      Z,VWUP
        CP      C_PD
        JR      Z,VWDN
        CP      20h             ; pisanje odmah vraca na kraj teksta
        JR      NC,VWEND
VW0:    XOR     A
VWEND:  PUSH    AF
        LD      HL,SAVESCR
        LD      DE,VIDEO
        LD      BC,15*32
        LDIR
        XOR     A
        LD      (BARLCK),A
        CALL    MSGOFF
        POP     AF
        RET
VWUP:   LD      HL,(VOFF)
        ADD     HL,BC
        LD      DE,(HCNT)
        PUSH    HL
        OR      A
        SBC     HL,DE
        POP     HL
        JR      C,VWSET
        EX      DE,HL           ; najstariji red
        JR      VWSET
VWDN:   LD      HL,(VOFF)
        OR      A
        SBC     HL,BC
        JR      C,VW0
        JR      Z,VW0
VWSET:  LD      (VOFF),HL
        LD      (VREM),HL
        LD      A,(BAR)
        CALL    ROWADR
        EX      DE,HL           ; DE = prvi red teksta
        LD      HL,SAVESCR-VIDEO
        ADD     HL,DE
        LD      (VLIVE),HL
        LD      B,A
        LD      A,15            ; red 15 je za poruku
        SUB     B
        LD      B,A
VD1:    PUSH    BC
        LD      BC,(VREM)       ; koliko jos redova iz spremnika
        LD      A,B
        OR      C
        JR      Z,VD2
        LD      HL,(HHEAD)
        OR      A
        SBC     HL,BC
        DEC     BC
        LD      (VREM),BC
        CALL    HADR
        LD      BC,32
        LDIR
        JR      VD3
VD2:    LD      HL,(VLIVE)
        LD      BC,32
        LDIR
        LD      (VLIVE),HL
VD3:    POP     BC
        DJNZ    VD1
        LD      DE,M_VIEW
        CALL    INMSG
        JP      VW1

; INMSG: poruka DE u zadnji red, a tekst ispod nje sacuvaj
INMSG:  LD      A,(INSV)
        OR      A
        JR      NZ,INM1
        INC     A
        LD      (INSV),A
        PUSH    DE
        LD      HL,INROW
        LD      DE,SAVEIN
        LD      BC,32
        LDIR
        POP     DE
INM1:   LD      HL,INROW
        JP      LINE32

; ============================================================
; PUNI EKRAN 32 x 16 (OutSoftware BBS, profil galaksija32)
;   Wemos prevodi ESC ~ g ... u ove kodove:
;   0E ukljuci, 0C brisi ekran, 10 red+20h stupac+20h,
;   0D brisi do kraja reda i novi red, 08 lijevo, 1D brisi znak
; ============================================================
FSON:   CALL    HSCREEN
        LD      A,(BAR)
        LD      (BARSV),A
        XOR     A
        LD      (BAR),A
        LD      (CHAT),A
        LD      (NLP),A
        INC     A
        LD      (FS),A
FSCLR:  XOR     A
        LD      (ROW),A
        LD      (COL),A
        JP      CLS

FSPUT:  LD      A,(FSARG)
        OR      A
        JR      NZ,FSPOS
        LD      A,C
        CP      20h
        JR      C,FSCTL
        CALL    CELL
        LD      (HL),C
        LD      A,(COL)
        INC     A
        LD      (COL),A
        CP      32
        RET     C
FSNL:   XOR     A
        LD      (COL),A
        LD      A,(ROW)
        CP      15
        JR      Z,FSNL1
        INC     A
        LD      (ROW),A
        RET
FSNL1:  LD      HL,VIDEO
        CALL    HPUSH
        LD      HL,VIDEO+32
        LD      DE,VIDEO
        LD      BC,15*32
        LDIR
        LD      HL,INROW
        LD      BC,32
        JP      BLANK

FSPOS:  DEC     A
        LD      (FSARG),A
        LD      A,C
        JR      Z,FSPOS1
        SUB     20h
        AND     0Fh
        LD      (ROW),A
        RET
FSPOS1: SUB     20h
        AND     1Fh
        LD      (COL),A
        RET

FSCTL:  CP      10h
        JR      Z,FSC1
        CP      13
        JR      Z,FSCR
        CP      12
        JR      Z,FSFF
        CP      8
        JR      Z,FSBS
        CP      1Dh
        RET     NZ
        CALL    CELL            ; brisi znak lijevo od kursora
        LD      (HL),' '
        LD      A,(COL)
        OR      A
        JR      NZ,FSDL1
        LD      A,(ROW)
        OR      A
        RET     Z
        DEC     A
        LD      (ROW),A
        LD      A,32
FSDL1:  DEC     A
        LD      (COL),A
        CALL    CELL
        LD      (HL),' '
        RET
FSC1:   LD      A,2
        LD      (FSARG),A
        RET
FSFF:   CALL    HSCREEN
        JP      FSCLR
FSBS:   LD      A,(COL)
        OR      A
        RET     Z
        DEC     A
        LD      (COL),A
        RET
FSCR:   CALL    CELL
        LD      A,(COL)
        LD      B,A
        LD      A,32
        SUB     B
        LD      C,A
        LD      B,0
        CALL    BLANK
        JP      FSNL

; kursor u punom ekranu
CURON:  LD      A,(FS)
        OR      A
        RET     Z
        CALL    CELL
        LD      A,(HL)
        LD      (CURCH),A
        LD      (HL),'_'
        LD      (CURAD),HL
        LD      A,1
        LD      (CURSH),A
        JP      BLON
CUROFF: LD      A,(CURSH)
        OR      A
        RET     Z
        XOR     A
        LD      (CURSH),A
        LD      (BLACT),A
        LD      HL,(CURAD)
        LD      A,(CURCH)
        LD      (HL),A
        RET

; ------------------------------------------------------------
; TREPTANJE KURSORA: 16 slika vidljiv, 16 slika skriven (0.32 s)
;   CURAD = mjesto kursora, CURCH = znak ispod njega
;   svako crtanje kursora pocinje iznova s vidljivim, pa
;   kursor pri pisanju ne nestaje
; ------------------------------------------------------------
BLON:   PUSH    AF
        XOR     A
        LD      (BLCNT),A
        INC     A
        LD      (BLACT),A
        POP     AF
        RET
BLINK:  LD      A,(BLACT)
        OR      A
        RET     Z
        LD      HL,BLCNT
        INC     (HL)
        LD      A,(HL)
        AND     0Fh
        RET     NZ
        BIT     4,(HL)
        LD      A,'_'
        JR      Z,BLINK1
        LD      A,(CURCH)
BLINK1: LD      HL,(CURAD)
        LD      (HL),A
        RET

CLS:    XOR     A
        LD      (BLACT),A
        LD      (INDRN),A
        LD      (INSV),A
        LD      HL,VIDEO
        LD      BC,512
        JP      BLANK

; tekst DE (zavrsava nulom) na HL
PUTS:   LD      A,(DE)
        OR      A
        RET     Z
        LD      (HL),A
        INC     HL
        INC     DE
        JR      PUTS

; tekst DE na HL, ostatak reda razmaci
LINE32: XOR     A               ; poruka u retku: kursor miruje
        LD      (BLACT),A
        LD      B,32
LN1:    LD      A,(DE)
        OR      A
        JR      Z,LN2
        INC     DE
        JR      LN3
LN2:    LD      A,' '
LN3:    LD      (HL),A
        INC     HL
        DJNZ    LN1
        RET

; ============================================================
; TIPKOVNICA (ne ceka; zvati jednom po slici)
;   izlaz: A = znak ili C_xxx, 0 = nista
; ============================================================
WAITKEY:
        EI
        HALT
        CALL    KEYS
        OR      A
        JR      Z,WAITKEY
        RET

KEYS:   CALL    BLINK
        LD      DE,KEYB+K_LST
        LD      BC,0            ; B = nova tipka, C = bit 0/1: K1/K2 jos drze
KY1:    LD      A,(DE)
        RRCA
        JR      C,KY4
        LD      A,E
        CP      K_RPT
        JR      Z,KY4
        LD      HL,K1
        CP      (HL)
        JR      NZ,KY2
        SET     0,C
        JR      KY4
KY2:    INC     HL
        CP      (HL)
        JR      NZ,KY3
        SET     1,C
        JR      KY4
KY3:    LD      B,A
KY4:    DEC     E
        JR      NZ,KY1

        LD      HL,K1
        BIT     0,C
        JR      NZ,KY5
        LD      (HL),0
KY5:    INC     HL
        BIT     1,C
        JR      NZ,KY6
        LD      (HL),0
KY6:    LD      A,B
        OR      A
        JR      Z,KYREP
        LD      A,(HL)          ; slobodno mjesto: K2, pa K1
        OR      A
        JR      Z,KY7
        DEC     HL
        LD      A,(HL)
        OR      A
        JR      Z,KY7
        XOR     A               ; vec su dvije tipke dolje
        RET
KY7:    LD      (HL),B
        LD      A,B
        LD      (KCUR),A
        LD      A,25            ; pola sekunde do ponavljanja
        LD      (KREP),A
        LD      A,B
        JR      DECODE

KYREP:  LD      A,(KCUR)        ; drzi li se jos zadnja tipka?
        OR      A
        RET     Z
        CP      (HL)
        JR      Z,KYR1
        DEC     HL
        CP      (HL)
        JR      Z,KYR1
        XOR     A
        LD      (KCUR),A
        RET
KYR1:   LD      B,A
        LD      HL,KREP
        DEC     (HL)
        LD      A,0
        RET     NZ
        LD      (HL),4
        LD      A,B
        CP      K_ENT           ; ENTER, BRK i DEL se ne ponavljaju
        LD      A,0
        RET     NC
        LD      A,B

DECODE: CP      1Bh
        JR      C,KLET
        CP      1Fh
        JP      C,KARR
        CP      K_BRK
        JP      Z,KBRK
        CP      K_DEL
        JP      Z,KDEL
        CP      K_LST
        JP      Z,BARTOG
        SUB     1Fh             ; znamenke i znakovi: tablica parova
        ADD     A,A
        LD      E,A
        LD      D,0
        LD      HL,SHIFT
        BIT     0,(HL)
        JR      Z,KD1
        INC     E
KD1:    LD      HL,KEYTAB
        ADD     HL,DE
        LD      A,(HL)
        RET
KLET:   ADD     A,40h
        LD      HL,KEYB+K_RPT   ; REPT (Insert) + X C Z S D = domaca slova
        BIT     0,(HL)
        JR      NZ,KLET1
        LD      HL,YUTAB
KYU1:   CP      (HL)
        INC     HL
        JR      Z,KYU2
        INC     HL
        BIT     7,(HL)
        JR      Z,KYU1
        JR      KLET1
KYU2:   LD      C,(HL)          ; veliko slovo
        LD      A,(LOWER)
        OR      A
        LD      A,C
        RET     Z
        LD      HL,SHIFT
        BIT     0,(HL)
        RET     Z
        CP      0C1h
        JR      Z,KYU3
        OR      80h             ; 5B-5E -> DB-DE
        RET
KYU3:   DEC     A               ; C1 -> C0
        RET
YUTAB:  DB      'X',5Bh,'C',5Ch,'Z',5Dh,'S',5Eh,'D',0C1h,0FFh
KLET1:  LD      HL,SHIFT
        BIT     0,(HL)
        RET     NZ
        LD      B,A             ; SHIFT + X C Z S = domaca slova
        LD      A,(LOWER)
        OR      A
        LD      A,B
        RET     NZ
        CP      'X'
        JR      Z,KL_C1
        CP      'C'
        JR      Z,KL_C2
        CP      'Z'
        JR      Z,KL_Z
        CP      'S'
        RET     NZ
        LD      A,5Eh
        RET
KL_C1:  LD      A,5Bh
        RET
KL_C2:  LD      A,5Ch
        RET
KL_Z:   LD      A,5Dh
        RET
KARR:   LD      HL,SHIFT
        LD      C,C_UP
        BIT     0,(HL)
        JR      NZ,KAR1
        LD      C,C_PU          ; uz SHIFT: cijela stranica
KAR1:   CP      1Bh
        LD      A,C
        RET     Z
        LD      A,B
        INC     C               ; C_DN = C_UP+1, C_PD = C_PU+1
        CP      1Ch
        LD      A,C
        RET     Z
        LD      A,B
        CP      1Dh
        LD      A,C_BS
        RET     Z
        LD      A,C_RT
        RET
KBRK:   LD      A,C_BRK
        RET
KDEL:   LD      A,C_DEL
        RET
KNONE:  XOR     A
        RET

; sa SHIFT, bez SHIFT
KEYTAB: DB      ' ',' '
        DB      ')','0'
        DB      '!','1'
        DB      34,'2'
        DB      '#','3'
        DB      '$','4'
        DB      '%','5'
        DB      '@','6'         ; ROM ovdje ima puni kvadrat
        DB      26h,'7'
        DB      '*','8'
        DB      '(','9'
        DB      ':',59
        DB      '_','-'
        DB      '<',44
        DB      '+','='
        DB      '>','.'
        DB      '?','/'
        DB      13,13

; ============================================================
; UPIT I ODGOVOR
; ============================================================
REQ0:   LD      (TXBUF),A       ; prazan upit tipa A
        XOR     A
        LD      (TXBUF+2),A
        RET

; RPC: posalji TXBUF, cekaj odgovor u RXBUF
;   NC = uspjeh; C = odustalo (QUICK) ili pritisnut BRK
RPC:    LD      HL,SEQ
        INC     (HL)
        LD      A,(HL)
        LD      (TXBUF+1),A
        LD      HL,TXBUF
        CALL    CHECK           ; HL = iza podataka, D=s1 E=s2
        LD      (HL),D
        INC     HL
        LD      (HL),E

RP0:    LD      B,6
RP1:    PUSH    BC
        EI
        HALT                    ; odmah nakon iscrtane slike
        DI
        CALL    XCHG
        LD      A,1
        LD      (RXFLAG),A
        EI
        JR      C,RP2
        LD      HL,RXBUF
        CALL    CHECK
        LD      A,(HL)
        CP      D
        JR      NZ,RP2
        INC     HL
        LD      A,(HL)
        CP      E
        JR      NZ,RP2
        LD      A,(SEQ)
        LD      HL,RXBUF+1
        CP      (HL)
        JR      NZ,RP2
        LD      A,(TXBUF)
        DEC     HL
        CP      (HL)
        JR      NZ,RP2
        POP     BC
        LD      A,(ERRSH)
        OR      A
        CALL    NZ,ERRCLR
        OR      A
        RET
RP2:    POP     BC
        DJNZ    RP1

        LD      A,(QUICK)
        OR      A
        SCF
        RET     NZ
        LD      DE,M_NORSP
        CALL    INMSG
        LD      A,1
        LD      (ERRSH),A
        CALL    SENDHELLO       ; mozda se Wemos ponovno pokrenuo
        LD      A,(KEYB+K_BRK)
        RRCA
        JR      C,RP0           ; isti broj upita, pa nema udvajanja
        CALL    ERRCLR
        SCF
        RET
ERRCLR: XOR     A
        LD      (ERRSH),A
        JP      MSGOFF

; CHECK: kontrolni zbroj okvira na HL -> D=s1, E=s2, HL = iza podataka
CHECK:  PUSH    HL
        INC     HL
        INC     HL
        LD      A,(HL)
        ADD     A,3
        LD      B,A
        POP     HL
        LD      DE,5A00h
CK1:    LD      A,(HL)
        ADD     A,D
        LD      D,A
        ADD     A,E
        LD      E,A
        INC     HL
        DJNZ    CK1
        RET

; XCHG (uz DI): posalji TXBUF i primi RXBUF; C = nema odgovora
XCHG:   LD      A,0FFh
        CALL    TXB
        LD      A,0D7h
        CALL    TXB
        LD      HL,TXBUF
        LD      A,(TXBUF+2)
        ADD     A,5
XC1:    PUSH    AF
        LD      A,(HL)
        INC     HL
        CALL    TXB
        POP     AF
        DEC     A
        JR      NZ,XC1

        LD      IX,RXBUF
        LD      HL,RXBIT
        LD      D,24            ; oko 64 ms do pocetka odgovora
        LD      C,250           ; najvise ovoliko bajtova ispred oznake
XC2:    CALL    RXB
        RET     C
        LD      A,E
        CP      0D7h
        JR      Z,XC3
        DEC     C
        JR      NZ,XC2
        SCF
        RET
XC3:    LD      D,2             ; dalje najvise oko 5 ms izmedju bajtova
        CALL    RXB             ; tip
        RET     C
        LD      (IX+0),E
        CALL    RXB             ; broj
        RET     C
        LD      (IX+1),E
        CALL    RXB             ; duljina
        RET     C
        LD      (IX+2),E
        LD      A,E
        CP      MAXPAY+1
        CCF
        RET     C
        ADD     A,2             ; + kontrolni zbroj
        LD      C,A
XC4:    CALL    RXB
        RET     C
        LD      (IX+3),E
        INC     IX
        DEC     C
        JR      NZ,XC4
        OR      A
        RET

; ------------------------------------------------------------
; RXB: jedan bajt u E; C = isteklo vrijeme (D * 2.7 ms)
;   HL = 203Ah, mijenja A i B. 160 T po bitu = 19200 na 3.072 MHz
; ------------------------------------------------------------
RXB:    LD      B,0
RB1:    BIT     0,(HL)          ; 12
        JR      Z,RB2           ; 7/12
        DJNZ    RB1             ; 13
        DEC     D
        JR      NZ,RB1
        SCF
        RET
RB2:    LD      B,8             ; 7
        LD      A,4             ; 7   do 1.5 bita od ruba
RB3:    DEC     A               ; 4
        JP      NZ,RB3          ; 10
        LD      A,0             ; 7
RB4:    LD      A,8             ; 7   ovih 160 T je jedan bit
RB5:    DEC     A               ; 4
        JP      NZ,RB5          ; 10
        LD      A,R             ; 9
        LD      A,(HL)          ; 7
        RRCA                    ; 4
        RR      E               ; 8
        DJNZ    RB4             ; 13
        LD      A,3             ; 7   zadnji bit jos traje: pricekaj stop bit,
RB6:    DEC     A               ; 4   inace bi nula u bitu 7 izgledala
        JP      NZ,RB6          ; 10  kao novi start bit
        OR      A               ; CF=0
        RET

; ------------------------------------------------------------
; TXB: posalji A; mijenja A, B, C. 160 T po bitu
; ------------------------------------------------------------
TXB:    LD      C,A
        OR      A
        CALL    TXBIT           ; start bit
        LD      B,8             ; 7
        NOP                     ; 4
TB1:    RRC     C               ; 8
        CALL    TXBIT           ; 17
        DJNZ    TB1             ; 13
        SCF                     ; 4   stop bit
        NOP                     ; 4
        NOP                     ; 4
        CALL    TXBIT
        RET
TXBIT:  LD      A,0             ; 7
        RRA                     ; 4   CF u bit 7
        LD      (LATCH),A       ; 13
        LD      A,5             ; 7
TB2:    DEC     A               ; 4
        JP      NZ,TB2          ; 10
        LD      A,0             ; 7   (samo vrijeme)
        NOP                     ; 4
        RET                     ; 10

; ------------------------------------------------------------
; klasicni okvir "__TERM2__" kojim se ukljucuje novi nacin rada
; ------------------------------------------------------------
SENDHELLO:
        DI
        XOR     A
        CALL    TXB
        XOR     A
        CALL    TXB
        LD      A,0FFh
        CALL    TXB
        LD      A,0D6h
        CALL    TXB
        LD      HL,HELTXT
        LD      DE,1000h        ; D = brojac, E = zbroj
SH1:    LD      A,(HL)
        INC     HL
        PUSH    AF
        ADD     A,E
        LD      E,A
        POP     AF
        CALL    TXB
        DEC     D
        JR      NZ,SH1
        LD      A,E
        CALL    TXB
        EI
        RET
HELTXT: DB      "__TERM2__       "

; nula na kraj primljenih podataka
RXTERM: LD      A,(RXBUF+2)
        LD      E,A
        LD      D,0
        LD      HL,RXPAY
        ADD     HL,DE
        LD      (HL),D
        RET

; ============================================================
; PORUKE   [=C-kvacica  \=C-crtica  ]=Z  ^=S
; ============================================================
M_FIND: DB      "TRA",5Dh,"IM WEMOS...",0
M_NOFW: DB      "WEMOS NE ODGOVARA ILI NEMA NOVI "
        DB      "FIRMWARE (TERM2).               "
        DB      "                                "
        DB      "PRITISNI BILO KOJU TIPKU.",0
M_TITLE:DB      "GALAKSIJA BBS 2",0
M_IDLE: DB      " IMENIK ",0
M_DIR1: DB      "BROJ = SPOJI",0
M_VIEW: DB      "RANIJE  GORE/DOLJE  ENTER=KRAJ",0
M_DIAL: DB      "SPAJANJE...",0
M_DIR2: DB      "U=ADRESA  O=OSVJE",5Dh,"I  I=IZLAZ",0
M_ADR:  DB      "ADRESA BBS-A                    "
        DB      "                                "
        DB      "NPR. BBS.RETROCAMPUS.COM:6561   "
        DB      "                                "
        DB      "BEZ PORTA VRIJEDI 23.           "
        DB      "ENTER = SPOJI   BRK = NATRAG",0
M_CONN: DB      " SPAJANJE ",0
M_ONL:  DB      " SPOJENO ",0
M_OFFL: DB      " PREKID ",0
M_LOST: DB      "VEZA PREKINUTA R=OPET BRK=IMENIK",0
M_FAIL: DB      "NIJE USPJELO  R=OPET  BRK=IMENIK",0
M_NORSP:DB      "WEMOS NE ODGOVARA.   BRK=PREKINI",0
M_MORE: DB      "--JO",5Eh,"--  TIPKA=DALJE BRK=SVE",0
M_CHAT: DB      "** BBS CHAT",0
M_CLS:  DB      "/CLS",0
M_MENU1:DB      "N DALJE P PREKID B BRZO I IZLAZ",0
M_QTIT: DB      "BRZI TEKSTOVI",0
M_QKEY: DB      "BROJ = PO",5Eh,"ALJI     BRK = NATRAG",0
M_QNO:  DB      " NEMA IH ZA OVAJ BBS.           "
        DB      "                                "
        DB      " UPI",5Eh,"I IH U PREGLEDNIKU, /BBS:",0
M_MENU2:DB      "S SLOVA:   E JEKA:   T TIPKE:",0

; ============================================================
; PROMJENJIVE
; ============================================================
LOWER:  DB      0               ; 1 = salji mala slova
CASE:   DB      0               ; 1 = ekran ima mala slova (javlja Wemos)
ECHO:   DB      0               ; 1 = sam ispisi poslano
KEYMODE:DB      0               ; 1 = svaka tipka odmah
KEYDEF: DB      0               ; pocetna vrijednost za ovaj BBS
SEQ:    DB      0
QUICK:  DB      0
ERRSH:  DB      0
CSTATE: DB      0               ; 0 prekid, 1 spajanje, 2 spojeno, 3 neuspjeh, 4 imenik
NEWS:   DB      0
ACTION: DB      0
COL:    DB      0
ROW:    DB      0
NLP:    DB      0
ROWCNT: DB      0
NOPAGE: DB      0
BAR:    DB      0               ; 1 = statusna traka vidljiva
BARLCK: DB      0
BARSV:  DB      0
FS:     DB      0               ; 1 = BBS crta puni ekran
FSARG:  DB      0               ; koliko jos bajtova polozaja slijedi
INSV:   DB      0               ; red 15 je sacuvan ispod poruke
CURSH:  DB      0               ; kursor je nacrtan
CURCH:  DB      0
CURAD:  DW      0
INDRN:  DB      0               ; broj polja koja zauzima nacrtani unos
INADR:  DW      0
BLACT:  DB      0               ; 1 = kursor trepti
BLCNT:  DB      0
HHEAD:  DW      0               ; sljedeci red u spremniku
HCNT:   DW      0               ; broj spremljenih redova, do 512
VOFF:   DW      0               ; za koliko smo redova unatrag
VREM:   DW      0
VLIVE:  DW      0
CHAT:   DB      0               ; 1 = u chatu, bez pauze
CHATPOS:DB      0
K1:     DB      0
K2:     DB      0
KCUR:   DB      0
KREP:   DB      0
DIRCNT: DB      0
DIRPOS: DW      0
INLEN:  DB      0
OLDLEN: DB      0
NAME:   DS      19
INFO:   DS      32
QKN:    DB      0               ; brzi tekst: broj, ima li ih
QKCNT:  DB      0
LASTRQ: DS      MAXIN+7         ; zadnji upit za spajanje
WORDBUF:DS      32
INBUF:  DS      MAXIN+2
OLDBUF: DS      MAXIN+2
TXBUF:  DS      3
TXPAY:  DS      MAXIN+4
RXBUF:  DS      3
RXPAY:  DS      MAXPAY+3

LOGO:   INCBIN  "logo.bin"

        END
