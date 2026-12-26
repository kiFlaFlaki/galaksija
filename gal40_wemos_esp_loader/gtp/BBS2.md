# Galaksija BBS terminal 2

Prema izvornom BBS klijentu i loaderu Aleksandra Miladinovića (MIT licenca).

## Instalacija
1. Napravi mapu `galaksija_loader` i u nju kopiraj `galaksija_loader.ino` i `galaksija_term.h`, pa je otvori u Arduino IDE. Obje datoteke moraju biti u istoj mapi.
2. Ploča i raspodjela memorije ostaju kao prije. Prevedi i prebaci na Wemos.
3. WiFi: upiši ga u `.ino` kao i dosad ili na stranici `http://<adresa Wemosa>/wifi`.
   Bez WiFi podataka Wemos nakon 15 s otvara svoju mrežu `GALAKSIJA-LOADER` (adresa `192.168.4.1`).
4. Na web stranici Wemosa pošalji `BBS2.gtp`.
5. Na Galaksiji: `OLD#BBS2`, zatim `RUN`.

## Ekran
- Nakon `RUN` oko 4 sekunde stoji naslovna slika. Bilo koja tipka je preskače.
- Tekst ima 15 redova.
- Statusna traka u prvom redu stalno je vidljiva u imeniku, a drugdje je skrivena.
- Dok si spojen, tipka **LIST** je pokaže (ime BBS-a i stanje veze) i opet sakrije.
  Dok je vidljiva, tekst ima 14 redova.
- Zadnji red je za unos, `--JOŠ--` i poruke.

Galaksija nema inverzne znakove, pa je traka od punih kvadrata s tekstom u tamnim otvorima.

## Tipke
| Tipka | Radnja |
|---|---|
| 1-9 | spoji se na BBS iz imenika |
| U / O / I | ručna adresa / osvježi popis / izlaz u BASIC |
| ENTER | pošalji redak |
| strelica lijevo / DEL | obriši znak / cijeli redak |
| strelica gore / dolje | čitaj raniji tekst red po red, uz SHIFT stranicu po stranicu |
| strelica desno | vrati zadnji poslani redak |
| SHIFT+6 | znak @ |
| SHIFT + X C Z S | Č Ć Ž Š |
| LIST | dok si spojen: pokaži ili sakrij statusnu traku |
| BRK | izbornik: N nastavi, P prekini vezu, I izlaz |

U izborniku još:
- **S** slova: V šalje velika, M mala (uz SHIFT velika). Važno za lozinke.
- **E** jeka: uključi ako ne vidiš ono što si poslao.
- **T** tipke: svaki pritisak odmah ide na BBS, bez ENTER.

Na `--JOŠ--` bilo koja tipka daje sljedeću stranicu, a BRK ispisuje sve do kraja.

U chatu na Retrocampusu nema te pauze: poruke stalno teku. Terminal chat prepoznaje
po naslovu `** BBS Chat 2.0 **`, a pauza se vraća kad izađeš iz njega (`/q` ili `.`).

## Čitanje ranijeg teksta
Pamti se zadnjih 512 redova trenutačne veze. Strelica gore otvara raniji tekst, i u chatu, i na
`--JOŠ--`, i nakon prekida veze. Na kraj vraća ENTER, BRK ili strelica dolje do dna. Ako počneš
pisati, tekst se također vraća na kraj i slovo ide u redak za unos.
Dok čitaš, nove poruke čekaju u Wemosu i ispišu se kad se vratiš.
Tekst se čuva u proširenoj memoriji 5000-921F (hex).

## Sinclair BBS (OutSoftware)
Redak u imeniku: `SINCLAIR BBS|bbs.outsoftware.it|21422`

Taj BBS sam crta cijeli zaslon 32 x 16, pa terminal prijeđe u puni ekran:
- nema retka za unos ni statusne trake, a svaka tipka odmah ide na BBS;
- BRK otvara izbornik, a strelica gore raniji tekst, kao i inače;
- za lozinku s malim slovima u izborniku prebaci **S** na M;
- inverzni tekst prikazuje se kao običan, jer ga Galaksija nema.

Ishod zadnjeg spajanja piše na dnu stranice `/bbs`.

## Imenik
`http://<adresa Wemosa>/bbs`, jedan BBS po retku: `IME|adresa|port`.
Ondje se bira i što šalje ENTER (CR LF, CR ili LF). Ako BBS preskače stranice, probaj CR.

## Prevođenje terminala
    pasmo BBS2.asm BBS2.bin        (logo.bin mora biti u istoj mapi)
    python ../../gal_gtp_builder/gal_build_gtp.py --bin BBS2.bin --out BBS2.gtp

Stari `BBS.gtp` radi i s novim firmwareom. `Format FS` briše i imenik i WiFi postavke.

## Naslovna slika
`logo.bin` ima 2048 bajtova: 64 x 192 točke, u blok-znakovima 80-BF (hex).
Prikazna rutina je iz hi-res programa Tomaža Šolca (2009), u obradi Aleksandra Miladinovića.
Ako je slika vodoravno pomaknuta, promijeni `PICHPOS` u `BBS2.asm` (sada 35).
Slika treba proširenu memoriju na adresama 6000-6FFF (hex).
