# TEC-1G hardware tests: how to run them

These five small programs check, one at a time, that a TEC-1G can talk over
its serial line and use an SD card. You load each one into the TEC-1G, press
a key, and it sends a report to your computer. You save the report and send
it back. You do not need to understand the report.

What each line of a report means is in [REPORTS.md](hwtest-reports.md), for
whoever reads them.

## What you need

- A TEC-1G with MON3, and its serial (FTDI) cable to your computer.
- CoolTerm on your computer (free, for Windows, macOS and Linux).
- A spare SD card of any size. **Everything on it will be erased.**
- balenaEtcher or Raspberry Pi Imager on your computer (both free).
- The test files: download
  [HWTEST.ZIP](https://github.com/jhlagado/tecos/raw/main/hwtest/HWTEST.ZIP)
  from GitHub and unzip it into a folder.

## Before you start (once)

### Set up CoolTerm

1. Plug in the serial cable and open CoolTerm.
2. Click **Options**. Under **Serial Port** choose the cable's port, then set:
   Baudrate **4800**, Data Bits **8**, Parity **none**, Stop Bits **2**, and
   no flow control (leave CTS, DTR and XON unticked).
3. Under **Transmit**, tick **Use transmit line delay** and set it to
   **10 ms**.
4. Click **OK**, then **Connect**.

### Make the test card

1. Put the SD card in your computer.
2. In **balenaEtcher**: click **Flash from file** and choose `testcard.img`,
   click **Select target** and choose the SD card, then click **Flash**.

   Or in **Raspberry Pi Imager**: for the operating system choose **Use
   custom** and pick `testcard.img`; for storage choose the SD card; click
   **Next**. If it asks about customisation, choose **No**. Confirm with
   **Yes**.
3. When it finishes, the computer may show a drive called **TECOS TEST**.
   That is right. Eject the card.

Use this card for T3, T4 and T5. Do not format it or put files on it.

## Running a test

Every test is run the same way.

1. **Load it.** On the TEC-1G, choose **Intel HEX Load** in MON3's menu. In
   CoolTerm choose **Connection > Send Text/Binary File** and pick the test's
   `.HEX` file. The TEC-1G shows `PASS` when it has loaded. Press a key.
2. **Start it.** Press `AD`, type `4000`, press `AD`, then `GO`. The LCD
   shows the test's name.
3. **Start saving.** In CoolTerm choose **Connection > Capture to
   Text/Binary File > Start**, and name the file after the test, for example
   `T1.txt`.
4. **Run it.** Press `GO` on the TEC-1G. Do anything the table below asks.
5. **Wait** until the LCD says `Done` or `Sent`.
6. **Stop saving.** In CoolTerm choose **Connection > Capture to
   Text/Binary File > Stop**. Press `AD` on the TEC-1G to go back to MON3.

| Test | File | Card | What you do in step 4 | Time |
| --- | --- | --- | --- | --- |
| T1 | `T1SEROUT.HEX` | none | nothing | 20 s |
| T2 | `T2SERIN.HEX` | none | see below | 1 min |
| T3 | `T3SDINIT.HEX` | test card | nothing | a few s |
| T4 | `T4SDREAD.HEX` | test card | nothing | 15 s |
| T5 | `T5SDWRIT.HEX` | test card | when the LCD asks `Write last block?`, press `GO` | a few s |

**T2:** you type on the **computer's** keyboard, in CoolTerm, not on the
TEC-1G's keypad. CoolTerm does not normally show what you type, so first
tick **Local Echo** in **Options**, under **Terminal**, and untick it again
after T2. Then, each time CoolTerm shows `T2 READY`, do the next of these:

1. Type `hello` exactly, and press Enter.
2. Choose **Connection > Send Text/Binary File** and pick `T2LINE.TXT`.
3. Press the Esc key.

Put the card in the TEC-1G before you start T3, T4 or T5.

Run the tests in order, T1 first. If one goes wrong, send what you have and
stop there: the later tests depend on the earlier ones.

## Sending the results

Send the saved files (`T1.txt` and so on). Add a line for each test if
anything looked odd on the LCD. For T3, T4 and T5, say what card you used:
the make and size printed on it, for example "SanDisk Ultra 16 GB".

## If something goes wrong

- **The TEC-1G shows `FAIL` when loading.** In CoolTerm's **Options**, under
  **Transmit**, also tick **Use transmit character delay** and set it to
  **1 ms**. Load again.
- **Nothing appears in CoolTerm.** Check the settings above, and that
  CoolTerm says it is connected. Then say so in your results: that is a
  result too.
- **The TEC-1G stops responding.** Press `RESET`, and send what was saved.
- **You want the SD card back.** When the tests are done, format it on your
  computer as usual.
