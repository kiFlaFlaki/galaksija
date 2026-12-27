## ESP Web Loader – Overview & Setup

This project is an **ESP8266‑based web loader for the Galaksija** home computer.

It has been tested on a **LOLIN (Wemos) D1 R1** board (ESP8266), but it should work with most other ESP8266 boards that:
- support **LittleFS**, and  
- have enough flash for both the sketch and filesystem.

### 1. Tools you need
 
You need:

- **Arduino IDE** (or PlatformIO, if you prefer)
- **ESP8266 board support** installed in Arduino IDE  
  (via *Boards Manager* → search for “LOLIN(WeMos) D1 R1” and install it)

### 2. Required libraries / headers

These headers are used in the sketch (they come with the ESP8266 core and LittleFS support):

```cpp
#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <ESP8266mDNS.h>
#include <ESP8266NetBIOS.h>
#include <FS.h>
#include <LittleFS.h>
#include <SoftwareSerial.h>
```

### 3. Wi‑Fi configuration

Edit the sketch and set your Wi‑Fi credentials:

```cpp
// ===================== WiFi =====================
const char* WIFI_SSID = "_ADD_YOUR_WIFI_SSID_";
const char* WIFI_PASS = "_ADD_YOUR_WIFI_PASSWORD_";
```

- If you leave these as the default placeholders, the ESP will **start in AP mode** with its own SSID/password (described later in this file).
- If you set them to your router credentials, make sure the network is **2.4 GHz** (ESP8266 does not support 5 GHz).

### 4. Board & flash settings in Arduino IDE

In **Tools → Board**, select:

- `LOLIN(Wemos) D1 R1` – or the ESP8266 board you are actually using.

In **Tools → Flash Size**, choose a layout that gives enough space for the filesystem. For example:

- **3MB (FS)** and **1MB (sketch)** – this is what I use.

Any similar partition that provides at least a couple of MB for **LittleFS** will work fine.

## How to Use the ESP Web Loader

### 1️⃣ Power and connect the ESP

#### 🔌 Galaksija UART pins

The sketch uses these pin definitions for the serial link between **ESP** and **Galaksija**:

```cpp
// ===================== Galaksija UART pins =====================
static const int8_t GAL_RX_PIN = D5; // ESP RX  <- Galaksija TX
static const int8_t GAL_TX_PIN = D6; // ESP TX  -> Galaksija RX
```

- **GAL_RX_PIN (D5)**: this is the **ESP’s RX** pin. It must be connected to **Galaksija’s TX / SAVE output**.  
- **GAL_TX_PIN (D6)**: this is the **ESP’s TX** pin. It must be connected to **Galaksija’s RX / LOAD input**.

> RX and TX are always **crossed**:  
> Galaksija TX ➜ ESP RX (`GAL_RX_PIN`),  
> ESP TX ➜ Galaksija RX (`GAL_TX_PIN`).

Don’t forget to connect **GND ↔ GND** between ESP and Galaksija, and (if needed) protect the ESP RX with a small resistor divider if Galaksija’s TX is at 5 V.

If you **don’t configure Wi‑Fi**, the ESP will start its **own Access Point (AP)** automatically.

**Default AP credentials:**
- **SSID:** GALAKSIJA-LOADER
- **Password:** 12345678

Just connect to that network from your phone or computer.

If you *do* want it on your home Wi‑Fi, edit the sketch:

```cpp
const char* WIFI_SSID = "YOUR_WIFI";
const char* WIFI_PASS = "YOUR_PASSWORD";
```

> ⚠️ **Important:** Wemos D1 R1 / ESP8266 only supports **2.4 GHz Wi‑Fi**.  
> If your router is 5 GHz only, the ESP will never connect.

---

### 2️⃣ Find the ESP on your network

The ESP announces itself as **GALAKSIJA**, so you can usually open it by name:

```
http://galaksija.local
```

On Windows, `http://galaksija/` usually works too. Some older Android phones don't support `.local` names.

If the name doesn't work, look up the IP address using one of these methods:

- Check the **router’s device list**
- Use the **FING** mobile app (Android/iOS) to scan your network
- Watch the serial monitor — the IP is printed at boot
- Start BBS Terminal 2 on the Galaksija — its directory screen shows the name and the IP

If you run more than one, change `NET_NAME` near the top of `galaksija_loader.ino`. The web page and the Galaksija
screen will still show `galaksija.local`, because that text is fixed.

---

### 3️⃣ Open the Web Loader

Open any browser (Chrome, Edge, Firefox, Safari) and go to:

```
http://galaksija.local
```

or use the IP address:

```
http://<ESP_IP_ADDRESS>
```

If you're using AP mode, the default IP is usually:

```
http://192.168.4.1
```

You should now see the **ESP Web Loader page**.

![Programs page: upload, program list, storage and settings](img/web-programs.png)

| BBS directory | On a phone |
|---|---|
| ![BBS directory page](img/web-directory.png) | ![Programs page on a phone](img/web-phone.png) |

**Settings and quick texts for a BBS**

![Settings and quick texts page](img/web-quick.png)

- **Programs:** upload `.gtp` files (or drag them onto the page), download and delete them, and see the free storage
- **BBS directory:** name, address and port for each BBS in BBS Terminal 2
- **Settings and quick texts:** ENTER, single keys and up to 9 texts for each BBS, opened from the BBS directory page
- **Connection data:** the first 1024 bytes of the last BBS connection, for finding problems
- **WiFi:** change the network without reflashing
- Modes, options and connection details are on the side of the Programs page

The pages are stored in the ESP, so they work without internet. The screenshots were made with the
firmware running on a computer.

---

### 4️⃣ Upload your GTP files

On the Programs page, choose your `.GTP` files and press **Upload**. They will be stored in the ESP filesystem.

You can also view or delete uploaded files directly from the page.

---

### 5️⃣ Load/Save from Galaksija

From your Galaksija, use the standard commands:

```
OLD#NAMEOFYOURGTP
```

to load a program, and:

```
SAVE#NAMEOFYOURGTP
```

to save one.

> The ESP emulates tape storage — but is **way faster and more reliable**.

---

<a id="bbs-terminal-2"></a>
### 6️⃣ BBS Terminal 2 (`gtp/BBS2.gtp`)

A telnet BBS terminal for the Galaksija 40, based on the original `BBS.gtp` client.
Tested on a real Galaksija with Retrocampus BBS and Sinclair BBS (OutSoftware).

#### Screenshots

|  |  |
|---|---|
| ![Hi-res title picture](img/bbs2-title.png)<br>Hi-res title picture | ![BBS directory](img/bbs2-directory.png)<br>BBS directory |
| ![Retrocampus BBS, first page](img/bbs2-retrocampus.png)<br>Retrocampus BBS, first page | ![Retrocampus chat](img/bbs2-chat.png)<br>Retrocampus chat |
| ![Scrolling back, with the status bar on](img/bbs2-scroll.png)<br>Scrolling back, with the status bar on | ![Menu (`BRK`)](img/bbs2-menu.png)<br>Menu (`BRK`) |
| ![Sinclair BBS in full-screen mode](img/bbs2-sinclair.png)<br>Sinclair BBS in full-screen mode | ![Sinclair BBS, first page of guest access](img/bbs2-sinclair-guest.png)<br>Sinclair BBS, first page of guest access |
| ![Quick texts](img/bbs2-quick.png)<br>Quick texts (`BRK`, then `B`) | ![Chat with lowercase letters](img/bbs2-lowercase.png)<br>Lowercase letters, with the new character EPROM |

Made in a simulator with the Galaksija character set. The Retrocampus page uses the menu text from the BBS's
[source code](https://github.com/sblendorio/petscii-bbs), and the Sinclair BBS pages use data received from the live
BBS. The chat messages and quick texts are examples.

#### Features

**Connection**
- BBS directory with up to 9 entries on screen, plus manual address entry
- Edit the directory in a browser at `http://<ESP address>/bbs`
- Change the WiFi network at `http://<ESP address>/wifi`, without reflashing
- Reliable link: the Galaksija asks and the ESP answers, damaged frames are repeated, and text waits until there is room for it
- Reconnect with one key after a dropped or failed connection; the scrollback is kept
- Idle connections are checked about once a minute, which prevents some drops and detects dead links
- ENTER can send CR LF, CR or LF, for all BBSes or for each one separately
- Remembers for each BBS whether keys are sent at once or after `ENTER`
- Handles the different line endings that BBSes use, without extra blank lines

**Screen**
- Hi-res title picture; any key skips it
- 16 text rows with word wrap at 32 columns
- You type right after the BBS prompt, such as the `:` in chat; if a message arrives while you type, your text moves down below it
- Quick texts: up to 9 saved texts per BBS, sent with `BRK` and a number
- Blinking cursor that stays visible while you type
- `--JOŠ--` pause after each full screen, switched off automatically in the Retrocampus chat
- Scroll back through the last 512 lines, also in chat; new messages wait while you read
- Optional status bar with the BBS name and connection state
- Č, Ć, Ž and Š are displayed; other accented letters are shown without accents
- Lowercase letters, including č, ć, ž, š and đ, on a Galaksija 2024 with the [new character EPROM](#lowercase)
- Full-screen 32x16 mode for `bbs.outsoftware.it`, port `21422`

#### Keys in the directory

| Key | Action |
|---|---|
| `1`-`9` | Connect to that BBS |
| `U` | Type an address, e.g. `BBS.RETROCAMPUS.COM:6561` (port 23 if left out) |
| `O` | Refresh the list |
| `I` or `BRK` | Exit to BASIC |

#### Keys while connected

| Key | Action |
|---|---|
| `ENTER` | Send the line |
| `←` | Delete a character |
| `DEL` | Clear what you've typed |
| `→` | Bring back the last line you sent |
| `↑` / `↓` | Scroll back / forward one line (hold to repeat) |
| `SHIFT` + `↑` / `↓` | Scroll back / forward one page |
| `LIST` | Show or hide the status bar |
| `BRK` | Open the menu |
| `BRK`, then `1`-`9` | Send a quick text |
| `SHIFT` + `6` | `@` |
| `SHIFT` + `X` `C` `Z` `S` | `Č` `Ć` `Ž` `Š` (in uppercase mode) |
| `REPT` + `X` `C` `Z` `S` `D` | `č` `ć` `ž` `š` `đ` in lowercase mode, capitals with `SHIFT` or in uppercase mode (`REPT` is `Insert` on the Galaksija 2024) |

While scrolling back, `ENTER` or `BRK` returns to the newest text. Typing a letter also returns and
adds the letter to what you're typing.

At the `--JOŠ--` pause, any key shows the next page and `BRK` shows the rest without pausing.
`↑` scrolls back without ending the pause.

#### Menu (`BRK`)

| Key | Action |
|---|---|
| `N`, `ENTER` or `BRK` | Continue |
| `P` | Disconnect and return to the directory |
| `1`-`9` | Send that quick text |
| `B` | Show the list of quick texts |
| `I` | Exit to BASIC |
| `S` | Letters sent as uppercase (`V`) or lowercase (`M`; `SHIFT` gives uppercase). Needed for case-sensitive passwords |
| `E` | Local echo. Turn it on if you can't see what you send |
| `T` | Send each key at once, without `ENTER` (until you disconnect) |

#### Settings for each BBS

Open `http://<ESP address>/bbs` and choose a BBS under **Settings and quick texts**.

- **ENTER sends:** CR LF, CR, LF, or the same as on the directory page.
- **Send keys:** "After ENTER", or "At once, one by one" for a BBS that starts with single-key questions.

Every connection to that BBS starts with these settings. `T` in the menu changes the keys only until you
disconnect. An address you type by hand uses the setting from the directory page and sends text after `ENTER`.

#### Quick texts

Open `http://<ESP address>/bbs`, choose a BBS under **Settings and quick texts** and save up to 9 texts of up to
60 characters. While connected, `BRK` and a number sends the text with ENTER, exactly as saved.
Anything you've already typed is sent in front of it.

Settings and quick texts belong to the BBS address and port, so enter them again if you change either one.
Don't save passwords there: anyone on your network can open the page.

#### Reconnect

When a connection drops or fails, `R` connects to the same BBS again and `BRK` returns to the directory.
Other letters and numbers do nothing, and `↑` still scrolls back. The earlier text stays until you connect
from the directory.

#### Full-screen mode (Sinclair BBS)

Directory entry: name `SINCLAIR BBS`, address `bbs.outsoftware.it`, port `21422`

The BBS draws the whole screen, so there is no status bar or pause, and every key is sent
at once. `←` or `DEL` deletes a character, `BRK` still opens the menu and `↑` still scrolls back. Inverse text is shown as normal text,
because the Galaksija has no inverse characters.

<a id="lowercase"></a>
#### Lowercase letters (Galaksija 2024)

The standard character EPROM has no lowercase letters. The Galaksija 2024 can show them with a different
font in chip **U4** (27C256).

1. Read your current U4 with an EPROM programmer and save a copy. Keep the original chip.
2. Write [`font/chargen_lowercase_27C256.bin`](font/chargen_lowercase_27C256.bin) to another 27C256.
   It holds the same 4 KB font 8 times to fill the chip. The font on its own is
   [`font/chargen_lowercase_4K.rom`](font/chargen_lowercase_4K.rom).
3. Switch the power off and swap the chips. Match the notch on the old chip.
4. To test it, type `BYTE &2900,97` in BASIC. A small `a` means the new font works, a `!` means the old one is still in use.
5. On the ESP's `/bbs` page, set **Screen letters** to "Upper and lower case" and press **Save directory**.

BBS2 then switches to lowercase mode by itself: you type small letters, and `SHIFT` gives capitals.
`S` in the menu switches back to capitals. With the standard EPROM, leave the setting on "Uppercase only".

BASIC still types only capitals. Capitals, digits and block graphics are the same as in the standard font.
Programs that use character codes 96-127, or a few of those above 191, will look different.

The `a`-`z` letters and `\ [ | ] ~` come from [Galaksija-Resources](https://github.com/DigitalVS/Galaksija-Resources)
by Vitomir Spasojević ([MIT license](font/LICENSE-font.txt)). `č ć ž š đ Đ ' { } ^ @` and the backtick were added for BBS2.

#### If a BBS skips a question

Some BBSes, such as Particles, take a single key as the answer. An `ENTER` after it then answers the next
question too.

1. In the [settings for that BBS](#settings-for-each-bbs), set **ENTER sends** to "CR" and **Send keys** to
   "At once, one by one".
2. Connect and answer each question with one key and no `ENTER`.
3. Press `BRK`, `T`, `N` before you type your name.

On Particles, answer `N`, `N`, `N`, `4` to get plain text in 40 columns.

If something else looks wrong, open `http://<ESP address>/trace`. It shows what the BBS and the Galaksija sent
each other. If you logged in, it can include your password, so check it before you share it.

#### Install

1. Put `galaksija_loader.ino` and `galaksija_term.h` together in one folder named `galaksija_loader`,
   and flash the ESP.
2. Upload `gtp/BBS2.gtp` on the ESP web page. Always update the firmware and `BBS2.gtp` together.
3. On the Galaksija, type `OLD#BBS2`, then `RUN`.

The program needs expansion RAM: it uses `5000-923F` (hex).

The source is [`gtp/BBS2.asm`](gtp/BBS2.asm)
(assembles with pasmo; keep `logo.bin` in the same folder).

The title picture uses the hi-res display routine by Tomaž Šolc, in Aleksandar Miladinović's version.

---

### Done!

You now have a working wireless loader for Galaksija 🎉  
If something doesn’t work, check: USB power, Wi‑Fi band (2.4 GHz), and the IP address.
