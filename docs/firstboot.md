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
  - a GLCD or VDP, if you want to test either display.
- A ROM chip with `tecos.rom` burned to it, in the monitor socket. Verify the programmed bytes with your programmer.
  The starter card includes `MON3.SVC` for running MON-3 programs under Tecos.
- An SD card with `starter.img` written to it, as you wrote the test card,
  with balenaEtcher or Raspberry Pi Imager. **Everything on the card is
  erased.**

When the imager finishes, **Windows may say the card needs formatting. Click
Cancel.** Formatting would erase Tecos's files. The computer cannot read the
card as a normal filesystem. Tecos reads the raw image.

## Before you start

With the board powered off, set the clock switch to **FAST** (4 MHz)
and leave the **keypad NMI jumper off**.

- **With a matrix keyboard:** set the **Matrix** switch on. Tecos uses the
  LCD and the matrix keyboard.
- **Without one:** set the **Matrix** switch off. Tecos then uses the serial
  line instead: connect CoolTerm with the same settings as for the hardware
  tests, and type in CoolTerm. Start a capture (**Connection > Capture to
  Text/Binary File > Start**) before you switch on.

Do not press the hex keypad while a program is running.

## The steps

Type each command on the keyboard and press Enter. `DIR` pauses after each
page. On the 20×4 LCD, a blinking cursor in the bottom-right cell marks
the pause. On serial, look for `[more]`. Press Space to continue or Esc
to end the listing.

| Step | Type | You should see |
| --- | --- | --- |
| 1 | Put the card in, then switch on. | Tecos starts on the character LCD with a matrix keyboard. The banner may scroll away as startup runs. Look for `A:SYSTEM>` on the LCD, VDP or GLCD. Startup can move the prompt to an attached display and blank the character LCD. |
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

## Application checks

With the matrix keyboard enabled, use a scratch file on A: such as the
newly built `SAMPLE.COM` for a copy check, or a scratch text file for
editing. Run `CMDR`, open F1 help, then press
Esc to return to the panels. Use F4 to edit the scratch text file and
F5 to copy the selected file to `B:WORK`. Use Tab to switch panels, then F10 to quit.
After a reset, reopen the copy and check its contents. On the matrix
keyboard, Fn+1 through Fn+9 give F1 through F9. Fn+0 gives F10.

Open a scratch file in TED and check F1 help, Ctrl+S to save and Ctrl+Q
to quit. If TED asks whether to discard changes, save first to keep them.

For a MON-3 program under Tecos, follow the [MON-3 example](mon3.md).
The example loads `MON3.SVC` from the card and uses Esc on the matrix
keyboard to return to Tecos.

On starter revision 95, leave LIVE editing and saving out of this run.
Inserting a line above an instruction with a `$` operand, such as `JP $`,
can silently save an incorrect address.

## Sending the results

For each step, say whether you saw what the table says. For any step that
differed, say what you saw instead, or send a photo of the screen. If you
used the serial line, send the CoolTerm capture as well. Say which card you
used (the make and size printed on it), the switch and jumper settings,
and whether the matrix keyboard, GLCD and VDP were fitted.

## If something goes wrong

- **Nothing on the screen at all.** Check the ROM chip is the right way round
  and fully in its socket, and that the **Matrix** switch is set as above.
  Check any attached VDP or GLCD for the prompt. Connect the serial terminal
  for early boot errors, even with a matrix keyboard.
- **`No volume mounted, error` and a number, then `R retry>`.** Tecos
  cannot read the card. Note the number, or take a photo. Check the card is
  in, then press `R` to try again.
- **`Disk reset failed` and `Enter retries`.** Note it, check the card, and
  press Enter to try again.
- **`Tecos needs 64K RAM` on serial.** Boot stopped during the RAM check.
  Check the 32 KB RAM chip in U9 and the expansion banking.
- **It stops responding.** Note the step and what was on the screen, press
  `RESET`, and send what you have.
- **You want to use the card again from the start.** Write `starter.img` to
  it again.
