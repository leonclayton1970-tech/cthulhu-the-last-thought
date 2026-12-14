; Cthulhu: The Last Thought, Z80 sound driver for the M1 ROM.
;
; Written for GNU as (z80-unknown-coff-as), no library, from the hardware notes
; in docs/neogeo-wiki and the emulator the cabinet runs (FBNeo: burn/snd/fm.c,
; burn/snd/ymdeltat.c, burn/drv/neogeo/neo_run.cpp). Nothing here is taken
; from another sound driver.
;
; Commands from the 68000 (one byte each, written to REG_SOUND 0x320000):
;   0x01        slot switch: silence, reply 0x01, wait in RAM   (the BIOS sends it)
;   0x03        reset                                           (the BIOS sends it)
;   0x10        play the theme from the start on ADPCM-B, looping
;   0x11        the same (kept for the in-game music)
;   0x12        stop the music
;   0x13        music volume low (duck)     0x14  music volume normal
;   0x15..0x19  the music of chapter 1..5, bar after bar (see chapter_play)
;   0x1A        the low sanity take from the next bar     0x1B  the normal take
;   0x21..0x2D  sound effects 1..13 on the six ADPCM-A channels
; Every command but 0x01 and 0x03 is answered with the command and bit 7 set.
; The answer is written once the command is safely in the queue, and it is
; cleared to 0 the moment a new command is taken, so a 68000 that waits for
; "command + 0x80" before it sends the next byte can never overrun the driver.
;
; A command arrives as an NMI. The handler only puts it in a ring buffer; the
; main loop does the work. 0x01 and 0x03 are acted on inside the handler, so
; they cannot be lost in a full queue.
;
; The hardware holds one command byte and no more (neo_run.cpp,
; SendSoundCommandZ80: the latch is overwritten). Measured in FBNeo with this
; driver: a second byte written less than 12 us after the first replaces it,
; and one written 12 to 40 us after it lands inside the handler, where the two
; can swap places or one can be lost. From 42 us on both arrive in order. So
; the 68000 waits for the answer (about 13 reads of REG_SOUND, 60 us) or
; leaves 100 us between bytes. Starting an effect then costs the Z80 about
; 0.5 ms, so a burst of six starts over 3 ms.
;
; Effects. A new effect goes to, in this order: the channel that already
; plays the same effect (it restarts), a free channel, or the channel with
; the lowest priority if that is not higher than the new effect's (the lowest
; numbered channel among equals). Otherwise the new effect is dropped. A
; channel is free again when the chip raises its end flag (port 6).
;
; Timer B raises the Z80 interrupt about 60 times a second and counts ticks;
; the main loop uses them to slide the music volume. FM and SSG stay silent,
; a sequencer for them can hang off the same tick.
;
; YM2610 registers: ports 4/5 hold SSG, ADPCM-B (0x10..0x1C), timers and FM
; channels 1 and 2; ports 6/7 hold ADPCM-A (0x00..0x2D) and FM channels 3, 4.
; Both sample kinds are addressed in 256 byte blocks; audio.inc (made by
; tools/gen_lt_audio.py) has the block numbers.

    .equ PORT_CMD,    0x00      ; read: command, also acknowledges the NMI
    .equ PORT_YMA,    0x04      ; first register set: address (read: busy, timer flags)
    .equ PORT_YMAD,   0x05      ; first register set: data
    .equ PORT_YMB,    0x06      ; second register set: address (read: ADPCM end flags)
    .equ PORT_YMBD,   0x07      ; second register set: data
    .equ PORT_NMION,  0x08      ; write: commands may interrupt (read: bank register)
    .equ PORT_REPLY,  0x0C

    ; work RAM, 0xF800..0xFFFF
    .equ q_head,      0xF800    ; word: where the NMI writes next, 0xF900 + index
    .equ q_tail,      0xF802    ; byte: index the main loop reads next
    .equ ticks,       0xF803    ; word: timer interrupts since the reset
    .equ last_tick,   0xF805    ; byte: low byte of ticks the main loop last saw
    .equ mus_on,      0xF806    ; byte: 1 while ADPCM-B plays
    .equ mus_vol,     0xF807    ; byte: ADPCM-B volume now
    .equ mus_goal,    0xF808    ; byte: the volume it slides to
    .equ new_fx,      0xF809    ; byte: effect being started, 1..12
    .equ ch_fx,       0xF810    ; 6 bytes: effect on each ADPCM-A channel, 0 = free
    .equ ch_pri,      0xF818    ; 6 bytes: its priority
    .equ seg_on,      0xF820    ; byte: 1 while chapter music plays, bar after bar
    .equ seg_take,    0xF821    ; byte: the take the bar now playing is from, 0 normal, 1 low sanity
    .equ low_want,    0xF822    ; byte: the take the game asks for
    .equ seg_idx,     0xF823    ; byte: the bar now playing, 0..SEG_COUNT-1
    .equ seg_off,     0xF824    ; word: that bar's first block, from the start of its take
    .equ seg_base,    0xF826    ; word: first block of the chapter's normal take
    .equ seg_cnt,     0xF828    ; word: ticks times 256 until the next bar is lined up
    .equ VARS_END,    0xF830
    .equ queue,       0xF900    ; ring buffer of commands, on a page boundary
    .equ QUEUE_LEN,   64        ; a power of two; "res 6,l" below wraps the index

    .equ VOL_NORMAL,  0xD0      ; ADPCM-B volume, 0xFF is the loudest
    .equ VOL_DUCK,    0x60
    .equ VOL_STEP,    0x10      ; change per tick: a duck takes 7 ticks, about 0.12 s
    .equ SFX_VOL,     0xDF      ; ADPCM-A channel: both speakers, level 0x1F (loudest)
    .equ TIMER_B,     198       ; (256 - 198) * 288 us = 16.7 ms
    .equ SEG_FIRST,   72 * 256  ; the next bar is lined up 72 ticks (1.2 s) into the one playing

    .org 0x0000
    di
    jp   start

    .org 0x0038                 ; timer interrupt
    jp   irq

    .org 0x0066                 ; command from the 68000
nmi:
    push af
    xor  a
    out  (PORT_REPLY),a         ; no answer stands while this command is in flight
    in   a,(PORT_CMD)
    cp   0x01
    jr   z,cmd_switch
    cp   0x03
    jr   z,cmd_reset
    push hl
    ld   hl,(q_head)
    ld   (hl),a
    inc  l
    res  6,l                    ; index modulo QUEUE_LEN
    push af
    ld   a,(q_tail)
    cp   l
    jr   z,1f                   ; the queue is full: this command is dropped
    ld   a,l
    ld   (q_head),a
1:  pop  af
    pop  hl
    or   0x80
    out  (PORT_REPLY),a
    pop  af
    retn

cmd_reset:
    di
    ld   sp,0xFFFF
    ld   hl,0
    push hl
    retn                        ; returns to address 0

cmd_switch:
    di
    xor  a
    out  (PORT_REPLY),a
    out  (PORT_CMD),a
    call silence
    ld   sp,0xFFFC
    ld   hl,stay_in_ram
    push hl
    retn
stay_in_ram:
    ld   hl,0xFFFD
    ld   (hl),0xC3              ; JP 0xFFFD, a loop that lives in RAM
    ld   (0xFFFE),hl
    ei                          ; silence stopped the timer, so nothing calls into the ROM
    ld   a,0x01
    out  (PORT_REPLY),a
    jp   0xFFFD

; ------------------------------------------------------------------ start
start:
    ld   sp,0xFFFC
    ld   hl,queue               ; the queue first: a command may arrive at any time
    ld   (q_head),hl            ; after a reset by command 0x03
    xor  a
    ld   (q_tail),a
    im   1
    ld   a,0x1E                 ; map the whole 64 KB ROM in a straight line
    in   a,(0x08)               ; 0xF000..0xF7FF
    ld   a,0x0E
    in   a,(0x09)               ; 0xE000..0xEFFF
    ld   a,0x06
    in   a,(0x0A)               ; 0xC000..0xDFFF
    ld   a,0x02
    in   a,(0x0B)               ; 0x8000..0xBFFF
    xor  a
    ld   hl,ticks               ; clear the variables after the queue pointers
    ld   b,VARS_END - ticks
1:  ld   (hl),a
    inc  hl
    djnz 1b
    ld   a,VOL_NORMAL
    ld   (mus_vol),a
    ld   (mus_goal),a
    call silence
    ld   d,0x01                 ; ADPCM-A master volume, 0x3F is the loudest
    ld   e,0x3F
    call ym_wb
    ld   d,0x26                 ; timer B period
    ld   e,TIMER_B
    call ym_wa
    ld   d,0x27                 ; load B, interrupt on B, clear its flag
    ld   e,0x2A
    call ym_wa
    out  (PORT_NMION),a         ; commands may arrive now
    ei

; ------------------------------------------------------------- main loop
main:
    ld   a,(q_tail)
    ld   l,a
    ld   a,(q_head)             ; low byte = index
    cp   l
    jr   nz,take
    ld   a,(ticks)              ; nothing queued: once a tick, the slow jobs
    ld   hl,last_tick
    cp   (hl)
    jr   z,main
    sub  (hl)                   ; ticks since the last look: none is lost if a command took long
    ld   b,a
    add  a,(hl)
    ld   (hl),a
1:  push bc
    call slide_volume
    call seg_step
    pop  bc
    djnz 1b
    jr   main

take:
    ld   h,queue >> 8
    ld   b,(hl)                 ; the command
    ld   a,l
    inc  a
    and  QUEUE_LEN - 1
    ld   (q_tail),a
    ld   a,b
    cp   0x10
    jr   z,cmd_theme
    cp   0x11
    jr   z,cmd_game_music
    cp   0x12
    jr   z,cmd_stop
    cp   0x13
    jr   z,cmd_duck
    cp   0x14
    jr   z,cmd_unduck
    cp   0x1A
    jr   z,cmd_low
    cp   0x1B
    jr   z,cmd_high
    sub  0x15                   ; 0x15..0x19: the music of chapter 1..5
    cp   5
    jr   c,cmd_chapter
    sub  0x21 - 0x15            ; 0x21 on: effect 0 on
    cp   SFX_COUNT
    jp   nc,main                ; anything else is ignored
    call play_sfx
    jp   main

cmd_theme:
    xor  a
    call music_play
    jp   main
cmd_game_music:
    ld   a,1
    call music_play
    jp   main
cmd_stop:
    di
    call music_off
    ei
    jp   main
cmd_duck:
    ld   a,VOL_DUCK
    ld   (mus_goal),a
    jp   main
cmd_unduck:
    ld   a,VOL_NORMAL
    ld   (mus_goal),a
    jp   main
cmd_low:                        ; sanity under 40: the harder take from the next bar
    ld   a,1
    ld   (low_want),a
    jp   main
cmd_high:
    xor  a
    ld   (low_want),a
    jp   main
cmd_chapter:
    call chapter_play
    jp   main

; ------------------------------------------- chapter music, bar after bar
; Each take is SEG_COUNT bars of SEG_BLOCKS blocks, every bar encoded on its
; own (gen_lt_audio.py). ADPCM-B plays with repeat on: at the end address it
; jumps to the start address and its decoder starts again (ymdeltat.c,
; "repeat start"). Both registers can be written while it plays, so while a
; bar plays the driver writes that bar's end and the start of the one to
; follow, which is the next bar of whichever take the game wants. The chip
; makes the jump; the driver only has to write somewhere inside the bar, and
; does it three quarters through, counted in timer ticks from the start.
; The wiki's register table says no more than "Repeat: loop when end address
; is reached"; that the addresses may change under way is read from the
; emulator's source and not tried on a real chip.

; a = chapter 0..4
chapter_play:
    add  a,a
    ld   l,a
    ld   h,0
    ld   de,chapters
    add  hl,de
    ld   e,(hl)
    inc  hl
    ld   d,(hl)
    ld   (seg_base),de
    di
    call music_off
    xor  a
    ld   (seg_idx),a
    ld   h,a
    ld   l,a
    ld   (seg_off),hl
    ld   a,(low_want)
    ld   (seg_take),a
    ld   d,0x1C                 ; clear the ADPCM-B end flag, then unmask all flags
    ld   e,0x80
    call ym_wa
    ld   e,0x00
    call ym_wa
    ld   d,0x11                 ; both speakers
    ld   e,0xC0
    call ym_wa
    call seg_start              ; the first bar: where it starts
    ld   de,SEG_BLOCKS - 1
    add  hl,de
    call seg_end                ; and where it ends
    ld   d,0x19                 ; Delta-N low, high
    ld   e,CHAP_DELTAN & 0xFF
    call ym_wa
    ld   d,0x1A
    ld   e,CHAP_DELTAN >> 8
    call ym_wa
    ld   a,(mus_goal)
    ld   (mus_vol),a
    ld   d,0x1B
    ld   e,a
    call ym_wa
    ld   d,0x10                 ; start, repeat at the end address
    ld   e,0x90
    call ym_wa
    ld   hl,SEG_FIRST
    ld   (seg_cnt),hl
    ld   a,1
    ld   (mus_on),a
    ld   (seg_on),a
    ei
    ret

; hl = first block of bar seg_off of take seg_take, and written as the start
; address. Interrupts must be off.
seg_start:
    ld   hl,(seg_base)
    ld   de,(seg_off)
    add  hl,de
    ld   a,(seg_take)
    or   a
    jr   z,1f
    ld   de,TAKE_BLOCKS
    add  hl,de
1:  ld   d,0x12
    ld   e,l
    call ym_wa
    ld   d,0x13
    ld   e,h
    jp   ym_wa

; hl = block to write as the end address. Interrupts must be off.
seg_end:
    ld   d,0x14
    ld   e,l
    call ym_wa
    ld   d,0x15
    ld   e,h
    jp   ym_wa

; once a tick
seg_step:
    ld   a,(seg_on)
    or   a
    ret  z
    ld   hl,(seg_cnt)
    ld   de,-256
    add  hl,de
    ld   (seg_cnt),hl
    ret  c                      ; not yet
    ld   de,SEG_TICKS           ; the same point of the next bar
    add  hl,de
    ld   (seg_cnt),hl
    di
    ld   hl,(seg_base)          ; the bar now playing: its last block is the end
    ld   de,(seg_off)
    add  hl,de
    ld   a,(seg_take)
    or   a
    jr   z,1f
    ld   de,TAKE_BLOCKS
    add  hl,de
1:  ld   de,SEG_BLOCKS - 1
    add  hl,de
    call seg_end
    ld   a,(seg_idx)            ; the bar that follows, round to the first after the last
    inc  a
    ld   hl,(seg_off)
    ld   de,SEG_BLOCKS
    add  hl,de
    cp   SEG_COUNT
    jr   c,2f
    xor  a
    ld   h,a
    ld   l,a
2:  ld   (seg_idx),a
    ld   (seg_off),hl
    ld   a,(low_want)           ; in the take the game wants now
    ld   (seg_take),a
    call seg_start
    ei
    ret

; ------------------------------------------------------- music on ADPCM-B
; a = track number, a row of the tracks table
music_play:
    ld   l,a
    ld   h,0
    add  hl,hl
    ld   d,h
    ld   e,l
    add  hl,hl
    add  hl,de                  ; six bytes a row
    ld   de,tracks
    add  hl,de
    di
    call music_off
    ld   d,0x1C                 ; clear the ADPCM-B end flag, then unmask all flags
    ld   e,0x80
    call ym_wa
    ld   e,0x00
    call ym_wa
    ld   d,0x11                 ; both speakers
    ld   e,0xC0
    call ym_wa
    ld   d,0x12                 ; 0x12..0x15: start low, high, end low, high
    ld   b,4
1:  ld   e,(hl)
    call ym_wa
    inc  hl
    inc  d
    djnz 1b
    ld   d,0x19                 ; 0x19, 0x1A: Delta-N low, high
    ld   b,2
2:  ld   e,(hl)
    call ym_wa
    inc  hl
    inc  d
    djnz 2b
    ld   a,(mus_goal)           ; start at the volume in force, no slide
    ld   (mus_vol),a
    ld   d,0x1B
    ld   e,a
    call ym_wa
    ld   d,0x10                 ; start, repeat at the end address
    ld   e,0x90
    call ym_wa
    ld   a,1
    ld   (mus_on),a
    ei
    ret

; stop ADPCM-B. Interrupts must be off.
music_off:
    ld   d,0x10
    ld   e,0x01                 ; reset: clears start and repeat
    call ym_wa
    ld   e,0x00
    call ym_wa
    xor  a
    ld   (mus_on),a
    ld   (seg_on),a
    ret

; once a tick: move the ADPCM-B volume one step towards mus_goal
slide_volume:
    ld   a,(mus_goal)
    ld   b,a
    ld   a,(mus_vol)
    cp   b
    ret  z
    jr   c,1f
    sub  VOL_STEP               ; too loud: down, not past the goal
    jr   c,2f
    cp   b
    jr   nc,3f
    jr   2f
1:  add  a,VOL_STEP             ; too quiet: up, not past the goal
    jr   c,2f
    cp   b
    jr   c,3f
2:  ld   a,b
3:  ld   (mus_vol),a
    ld   d,0x1B
    ld   e,a
    di
    call ym_wa
    ei
    ret

; ----------------------------------------------------- effects on ADPCM-A
; a = effect 0..11
play_sfx:
    ld   l,a
    inc  a
    ld   (new_fx),a
    ld   h,0
    add  hl,hl
    ld   d,h
    ld   e,l
    add  hl,hl
    add  hl,de                  ; six bytes a row
    ld   de,sfx_table
    add  hl,de
    push hl
    pop  ix                     ; ix = the effect's row
    di
    call free_ended

    ld   a,(new_fx)             ; 1. a channel that plays this effect already
    ld   b,a
    ld   hl,ch_fx
    ld   c,0
1:  ld   a,(hl)
    cp   b
    jr   z,sfx_start
    inc  hl
    inc  c
    ld   a,c
    cp   6
    jr   nz,1b

    ld   hl,ch_fx               ; 2. a free channel
    ld   c,0
2:  ld   a,(hl)
    or   a
    jr   z,sfx_start
    inc  hl
    inc  c
    ld   a,c
    cp   6
    jr   nz,2b

    ld   hl,ch_pri              ; 3. the channel with the lowest priority
    ld   c,0
    ld   d,0xFF                 ; d = lowest so far, e = its channel
3:  ld   a,(hl)
    cp   d
    jr   nc,4f
    ld   d,a
    ld   e,c
4:  inc  hl
    inc  c
    ld   a,c
    cp   6
    jr   nz,3b
    ld   a,(ix+4)
    cp   d
    jr   c,sfx_done             ; everything playing matters more: drop the new one
    ld   c,e

sfx_start:                      ; c = channel 0..5
    ld   b,0
    ld   hl,ch_fx
    add  hl,bc
    ld   a,(new_fx)
    ld   (hl),a
    ld   hl,ch_pri
    add  hl,bc
    ld   a,(ix+4)
    ld   (hl),a
    ld   hl,chan_bit
    add  hl,bc
    ld   b,(hl)                 ; b = the channel's bit

    ld   d,0x00                 ; stop the channel
    ld   a,b
    or   0x80
    ld   e,a
    call ym_wb
    ld   d,0x1C                 ; clear its end flag (this masks it), then unmask
    ld   e,b
    call ym_wa
    ld   e,0x00
    call ym_wa
    ld   a,0x10                 ; start address, low byte
    add  a,c
    ld   d,a
    ld   e,(ix+0)
    call ym_wb
    ld   a,0x18                 ; start address, high byte
    add  a,c
    ld   d,a
    ld   e,(ix+1)
    call ym_wb
    ld   a,0x20                 ; end address, low byte
    add  a,c
    ld   d,a
    ld   e,(ix+2)
    call ym_wb
    ld   a,0x28                 ; end address, high byte
    add  a,c
    ld   d,a
    ld   e,(ix+3)
    call ym_wb
    ld   a,0x08                 ; speakers and level
    add  a,c
    ld   d,a
    ld   e,(ix+5)
    call ym_wb
    ld   d,0x00                 ; play
    ld   e,b
    call ym_wb
sfx_done:
    ei
    ret

; Mark the channels whose sample has ended as free and clear their end flags.
; Interrupts must be off.
free_ended:
    in   a,(PORT_YMB)           ; bit n set: ADPCM-A channel n reached its end address
    and  0x3F
    ret  z
    ld   e,a
    ld   hl,ch_fx
    ld   b,6
1:  rra
    jr   nc,2f
    ld   (hl),0
2:  inc  hl
    djnz 1b
    ld   d,0x1C                 ; clear those flags (this masks them), then unmask
    call ym_wa
    ld   e,0x00
    call ym_wa
    ret

; ------------------------------------------------------------- interrupt
irq:
    push af
    push de
    push hl
    ld   d,0x27                 ; clear the timer flag, keep it running
    ld   e,0x2A
    call ym_wa
    ld   hl,(ticks)
    inc  hl
    ld   (ticks),hl
    pop  hl
    pop  de
    pop  af
    ei
    reti

; ------------------------------------------------------------ chip access
; d = register, e = value. The address and data writes belong together, so
; code outside the interrupt handler calls these with interrupts off.
ym_wa:                          ; first register set (ports 4 and 5)
    push af
1:  in   a,(PORT_YMA)           ; wait while the chip is busy
    rlca
    jr   c,1b
    ld   a,d
    out  (PORT_YMA),a
    nop
    nop
    ld   a,e
    out  (PORT_YMAD),a
    pop  af
    ret

ym_wb:                          ; second register set (ports 6 and 7)
    push af
1:  in   a,(PORT_YMA)
    rlca
    jr   c,1b
    ld   a,d
    out  (PORT_YMB),a
    nop
    nop
    ld   a,e
    out  (PORT_YMBD),a
    pop  af
    ret

; Everything quiet and the timer stopped. Used at the start and before the
; BIOS swaps the M1 ROM.
silence:
    ld   d,0x27                 ; timers off, their interrupts off, flags cleared
    ld   e,0x30
    call ym_wa
    ld   d,0x28                 ; FM keys off
    ld   e,0x01
    call ym_wa
    ld   e,0x02
    call ym_wa
    ld   e,0x05
    call ym_wa
    ld   e,0x06
    call ym_wa
    ld   d,0x80                 ; FM: fastest release on every operator, so a note
    ld   e,0xFF                 ; another driver left dies at once
1:  call ym_wa
    call ym_wb
    inc  d
    ld   a,d
    cp   0x90
    jr   nz,1b
    ld   d,0x08                 ; SSG volumes 0
    ld   e,0
    call ym_wa
    ld   d,0x09
    call ym_wa
    ld   d,0x0A
    call ym_wa
    ld   d,0x07                 ; SSG mixer all off
    ld   e,0x3F
    call ym_wa
    ld   d,0x22                 ; LFO off
    ld   e,0
    call ym_wa
    ld   d,0x00                 ; ADPCM-A: stop all six channels
    ld   e,0xBF
    call ym_wb
    ld   d,0x10                 ; ADPCM-B: reset, then released
    ld   e,0x01
    call ym_wa
    ld   e,0x00
    call ym_wa
    ld   d,0x1C                 ; clear every end flag (this masks them), then unmask
    ld   e,0xBF
    call ym_wa
    ld   e,0x00
    call ym_wa
    ret

; ------------------------------------------------------------------ data
    .include "audio.inc"

chan_bit:
    .byte 0x01, 0x02, 0x04, 0x08, 0x10, 0x20

; music tracks: start block, end block, Delta-N. Row 0 is command 0x10, row 1
; command 0x11.
tracks:
    .word THEME_START, THEME_END, THEME_DELTAN
    .word THEME_START, THEME_END, THEME_DELTAN
; chapter music: first block of each chapter's normal take
chapters:
    .word CH1_START, CH2_START, CH3_START, CH4_START, CH5_START

; effects 1..13: start block, end block, priority 0..7, speakers and level
sfx_table:
    .word SFX01_START, SFX01_END
    .byte 2, SFX_VOL            ; 1 revolver shot
    .word SFX02_START, SFX02_END
    .byte 3, SFX_VOL            ; 2 shotgun
    .word SFX03_START, SFX03_END
    .byte 1, SFX_VOL            ; 3 enemy hit
    .word SFX04_START, SFX04_END
    .byte 4, SFX_VOL            ; 4 relic pickup
    .word SFX05_START, SFX05_END
    .byte 3, SFX_VOL            ; 5 dash
    .word SFX06_START, SFX06_END
    .byte 6, SFX_VOL            ; 6 low sanity warning
    .word SFX07_START, SFX07_END
    .byte 5, SFX_VOL            ; 7 ward
    .word SFX08_START, SFX08_END
    .byte 5, SFX_VOL            ; 8 gate
    .word SFX09_START, SFX09_END
    .byte 6, SFX_VOL            ; 9 psychic pulse
    .word SFX10_START, SFX10_END
    .byte 7, SFX_VOL            ; 10 roar
    .word SFX11_START, SFX11_END
    .byte 7, SFX_VOL            ; 11 death
    .word SFX12_START, SFX12_END
    .byte 7, SFX_VOL            ; 12 victory sting
    .word SFX13_START, SFX13_END
    .byte 7, SFX_VOL            ; 13 the Great Dreamer's roar (Leon's recording)
