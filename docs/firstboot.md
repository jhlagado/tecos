# TEC-1G: the first boot of Tecos

A short checklist for the first time Tecos runs on a TEC-1G, from its own ROM
and the starter card. Each step says what to type and what you should see.
Note anything that differs, or take a photo of the screen, and send it back.
You do not need to understand what each command does.

Run the hardware tests ([hwtest.md](hwtest.md)) first: they check the serial
line and the SD card on their own.

## What you need

- A TEC-1G with:
  - the 32 KB expansion RAM chip fitted in U9 (without it Tecos stops at
    start-up with `Tecos needs 64K RAM`);
  - the GPIO board with its microSD module;
  - the matrix keyboard, if you have one;
  - the GLCD, if you have one (it is not needed).
- A ROM chip with `tecos.rom` burned to it, in place of MON3. Keep the MON3
  chip to put back afterwards.
- An SD card with `starter.img` written to it, as you wrote the test card,
  with balenaEtcher or Raspberry Pi Imager. **Everything on the card is
  erased.**

When the imager finishes, **Windows may say the card needs formatting. Click
Cancel.** Formatting would erase Tecos's files. The computer cannot read the
card, and that is expected: only the TEC-1G can.

## Before you start

- **With a matrix keyboard:** set the **Matrix** switch on. Tecos uses the
  LCD and the matrix keyboard.
- **Without one:** set the **Matrix** switch off. Tecos then uses the serial
  line instead: connect CoolTerm with the same settings as for the hardware
  tests, and type in CoolTerm. Start a capture (**Connection > Capture to
  Text/Binary File > Start**) before you switch on.

Do not press the hex keypad while a program is running.

## The steps

Type each command on the keyboard and press Enter.

| Step | Type | You should see |
| --- | --- | --- |
| 1 | Put the card in, then switch on. | `Tecos 0.1 for TEC-1G`, then the prompt `A:SYSTEM>`. With a GLCD, the screen moves to the GLCD. |
| 2 | `DIR` | A list of files, among them `SAMPLE.ASM`, `TAS.COM` and `TED.COM`. |
| 3 | `TAS SAMPLE` | The assembler runs and returns to `A:SYSTEM>`. |
| 4 | `DIR` | `SAMPLE.COM` is now in the list. |
| 5 | `SAMPLE` | `Hello from Tecos.`, the screen's size (`Screen: 20 by 4` on the LCD), a line on the LCD, `123456` on the 7-segment digits, and a beep. |
| 6 | `CD A:BASIC` | The prompt changes to `A:BASIC>`. |
| 7 | `TYPE TIMES.BAS` | A short BASIC program. |
| 8 | `BASEC TIMES` | The BASIC compiler runs and returns to `A:BASIC>`. |
| 9 | `TIMES` | It asks for your name and a number, then prints that number's times table. |
| 10 | `CD A:SYSTEM` | The prompt changes back to `A:SYSTEM>`. |
| 11 | `B:` | The prompt changes to `B:WORK>`. |
| 12 | `COPY A:SAMPLE.ASM B:` | The prompt comes back. |
| 13 | `DIR` | `SAMPLE.ASM` on B:. |
| 14 | Switch off, wait five seconds, switch on. | `Tecos 0.1 for TEC-1G` and `A:SYSTEM>` again. |
| 15 | `DIR` | `SAMPLE.COM` is still there. |
| 16 | `CD A:BASIC` then `DIR` | `TIMES.COM` is still there. |
| 17 | `B:` then `DIR` | `SAMPLE.ASM` is still on B:. |

**With a GLCD**, two more:

| Step | Type | You should see |
| --- | --- | --- |
| 18 | `CON LCD` | The prompt moves to the LCD. |
| 19 | `CON GLCD` | The prompt moves back to the GLCD. |

## Sending the results

For each step, say whether you saw what the table says. For any step that
differed, say what you saw instead, or send a photo of the screen. If you
used the serial line, send the CoolTerm capture as well. Say which card you
used (the make and size printed on it), and whether a matrix keyboard and a
GLCD were fitted.

## If something goes wrong

- **Nothing on the screen at all.** Check the ROM chip is the right way round
  and fully in its socket, and that the **Matrix** switch is set as above.
  Without a matrix keyboard, look in CoolTerm instead of on the LCD.
- **`No volume mounted, error` and a number, then `R retry>`.** Tecos
  cannot read the card. Note the number, or take a photo. Check the card is
  in, then press `R` to try again.
- **`Disk reset failed` and `Enter retries`.** Note it, check the card, and
  press Enter to try again.
- **`Tecos needs 64K RAM`.** The 32 KB RAM chip in U9 is missing or not
  working.
- **It stops responding.** Note the step and what was on the screen, press
  `RESET`, and send what you have.
- **You want to use the card again from the start.** Write `starter.img` to
  it again.
- **You want MON3 back.** Switch off and put the MON3 chip back.
