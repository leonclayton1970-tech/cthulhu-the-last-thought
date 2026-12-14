| Cthulhu: The Last Thought. Neo Geo, 68000 assembly, no library.
| Leon's design: docs/lastthought (pitch v2 and low-level design v2, 6 Dec 2026).
|
| main.s   header, boot, clock, state machine, video flush, fix layer and HUD
| play.s   the simulation: investigator, enemies, shots, relics, director
| draw.s   turns the simulation into sprite control data
|
| Hardware facts are from wiki.neogeodev.org (copies in docs/neogeo-wiki) and
| were proven on FBNeo by src/ngtest. Page numbers below are the design's.

    .equ REG_P1CNT,     0x300000        | joystick 1, active low: D C B A R L D U
    .equ REG_DIPSW,     0x300001        | any write kicks the watchdog
    .equ REG_SOUND,     0x320000
    .equ REG_STATUS_B,  0x380000        | bit 0 start 1, bit 1 select 1, active low
    .equ REG_PALBANK,   0x3A000F
    .equ REG_CRTFIX,    0x3A001B
    .equ VRAM,          0x3C0000        | +0 address, +2 data, +4 step
    .equ REG_LSPCMODE,  0x3C0006        | read: bit 3 set on a 50 Hz board
    .equ REG_IRQACK,    0x3C000C
    .equ PALRAM,        0x400000
    .equ FIXMAP,        0x7000
    .equ SCB2,          0x8000
    .equ SCB3,          0x8200
    .equ SCB4,          0x8400
    .equ BIOS_SYSTEM_MODE,  0x10FD80
    .equ BIOS_MVS_FLAG,     0x10FD82    | 0 on a home console, 0x80 on an arcade board
    .equ REG_SRAMLOCK,      0x3A000D
    .equ REG_SRAMUNLOCK,    0x3A001D
    .equ BRAM_SLOTS,        0xD00124    | backup RAM: eight slots of NGH number and block number,
    .equ BRAM_DATA,         0xD00320    | and the blocks, 0x1000 bytes each
    .equ NGH,               0x0AA2

    | What is kept through power off (p.14: "MVS backup RAM only within BIOS allocation; AES
    | memory card optional, otherwise session-only score"). The header names this block; the
    | system ROM copies it in from backup RAM before the game starts. See SavePut.
    .equ SaveBlk,   0x10E000
    .equ SV_MAGIC,  SaveBlk+2           | 'LT01'
    .equ Met,       SaveBlk+6           | met, as RunMet: the bestiary's pages that are filled
    .equ Seen,      SaveBlk+8           | a run has reached 20:00: the scene may be skipped and watched again
    .equ Opt,       SaveBlk+9           | bit 0: reduced flashes and shake (p.3)
    .equ Hero,      SaveBlk+10          | the investigator chosen: 0 the detective, 1 the archivist
    .equ Seed,      SaveBlk+12          | the seed chosen, 1..9999, or 0 for a different run every time
    .equ SV_SUM,    SaveBlk+14
    .equ Best,      SaveBlk+16          | best score
    .equ Ranks,     SaveBlk+20          | the table, best first
    .equ N_RANK,    8
    .equ RK_WON,    0                   | 1 when the run reached 20:00
    .equ RK_HERO,   1
    .equ RK_SEC,    2
    .equ RK_SCORE,  4
    .equ RK_SEED,   8
    .equ RK_SIZE,   12
    .equ SAVE_SIZE, 20+N_RANK*RK_SIZE
    .equ BIOS_USER_REQUEST, 0x10FDAE
    .equ SYSTEM_INT1,       0xC00438
    .equ SYSTEM_RETURN,     0xC00444

    | sprite numbers, back to front (p.8: stable strip IDs by draw priority)
    .equ SPR_ARENA,  1                  | 20 strips
    .equ SPR_SKY,    1                  | the 20:00 scene, 19 strips a layer, back to front:
    .equ SPR_DREAM,  20                 | sky and far sea, the Dreamer, the near sea he rises
    .equ SPR_DTENT,  39                 | behind, the parted sea with the witness. Between the
    .equ SPR_SEA,    51                 | Dreamer and the near sea, four tentacles of three
    .equ SPR_FRONT,  70                 | strips (91 sprites on a line at most, of the 96)
    .equ SPR_WIT,    89                 | the witness, three strips, in front of the parted sea
    .equ WIT_X,      144                | the left of the witness's 48 px cell, and its top below
    .equ WIT_Y,      155                | the top of the parted sea layer (which rests at y -4)
    .equ SPR_PICK,   21                 | 12 relics, 2 strips
    .equ SPR_TELE,   45                 | 12 summoning marks, 2 strips
    .equ SPR_PULSE,  69                 | Elder Pulse ring, 8 strips
    .equ SPR_MRING,  77                 | two Mi-Go pulse rings, 8 strips each
    .equ SPR_ENEMY,  93                 | 48 enemies, 2 strips
    .equ SPR_WARD,   189                | ward aura, 2 strips
    .equ SPR_PLAYER, 191                | investigator, 2 strips
    .equ SPR_MUZZLE, 193
    .equ SPR_PSHOT,  194                | 48 shots
    .equ SPR_ESHOT,  242                | 40 hostile shots
    .equ SPR_PART,   282                | 24 sparks and splashes, 2 strips
    .equ SPR_ENEMY3, 330                | four third strips, handed out each frame: a Shoggoth is 48 px wide
    .equ SPR_ELITE,  334                | the Star-spawn's right half, 2 strips (64 px; one alive at a time)
    .equ SPR_TENT,   336                | eight tentacles, 3 strips each (a Star-spawn's line uses five)
    .equ SPR_STORM,  360                | R'lyeh's psychic bolt: its mark, 2 strips, then the bolt, 1 strip
    .equ SPR_WAVE,   363                | four Resonator waves, 2 strips
    .equ SPR_FLAME,  371                | the Black Flame, 3 strips
    .equ SPR_RITE,   374                | the Hand or the Eye, 4 strips; the Necronomicon uses 3
    .equ SPR_SYM,    378                | the Shoggoth Symbiote in flight, 2 strips
    .equ SPR_END,    380
    .equ N_GROW, 3                      | Antarctica's growths: G_T steps left, G_X, G_Y its foot,
    .equ G_T, 0                         | G_DRAWN the picture in its sprites. They are drawn on the
    .equ G_X, 2                         | last three tentacle slots.
    .equ G_Y, 4
    .equ G_DRAWN, 6
    .equ G_HP, 8                        | what shooting it has left of it (Leon, 7 Dec 2026)
    .equ G_SIZE, 10
    .equ N_WAVE, 4                      | W_T steps left, W_N hits left, W_HIT the enemies it has struck
    .equ W_T, 0
    .equ W_N, 1
    .equ W_X, 2
    .equ W_Y, 6
    .equ W_VX, 10
    .equ W_VY, 12
    .equ W_DMG, 14
    .equ W_DIR, 16
    .equ W_HIT, 17
    .equ W_SIZE, 20
    .equ N_TENT, 8                      | TN_T steps left (shown from 40 down), TN_X, TN_Y base, TN_FLIP
    .equ TN_T, 0
    .equ TN_X, 2
    .equ TN_Y, 4
    .equ TN_FLIP, 6
    .equ TN_SIZE, 8
    .equ N_MRING, 2                     | Mi-Go pulse rings: R_T steps left, R_X, R_Y centre
    .equ R_T, 0
    .equ R_X, 2
    .equ R_Y, 4
    .equ R_SIZE, 8
    .equ SPR_DYN,    SPR_PICK           | first sprite the shadow flush covers

    .equ N_ENEMY, 48
    .equ N_PSHOT, 48
    .equ N_ESHOT, 40
    .equ N_PICK,  12
    .equ N_TELE,  12
    .equ N_PART,  24

    | enemy record, 32 bytes (p.9)
    .equ E_TYPE, 0                      | 0 free, 1 Deep One, 2 cultist
    .equ E_STATE, 1
    .equ E_X, 2                         | long, pixels << 8, feet centre
    .equ E_Y, 6
    .equ E_VX, 10
    .equ E_VY, 12
    .equ E_HP, 14
    .equ E_T, 16
    .equ E_FLASH, 18
    .equ E_FLIP, 19
    .equ E_ANIM, 20
    .equ E_DRAWN, 22
    .equ E_AIT, 24
    .equ E_FACE, 25                     | 0..7 like the investigator's facing
    .equ E_DATTR, 26
    .equ E_BURN, 28                     | alight: steps left
    .equ E_STUN, 29                     | held by the Hand: steps left
    .equ E_SIZE, 32
    | shot record, 16 bytes
    .equ S_ON, 0
    .equ S_LIFE, 1
    .equ S_X, 2
    .equ S_Y, 6
    .equ S_VX, 10
    .equ S_VY, 12
    .equ S_DMG, 14
    .equ S_SIZE, 16
    | relic, warning and particle records, 12 bytes
    .equ P_TYPE, 0
    .equ P_HID, 1                       | a relic: hidden until sanity is under 60
    .equ P_T, 2                         | word, ticks left
    .equ P_X, 4                         | word, pixels
    .equ P_Y, 6
    .equ P_DRAWN, 8
    .equ P_SIZE, 12

    .include "assets.inc"

| ------------------------------------------------------------------ work RAM
    .set ramptr, 0x100000
    .macro rb name, n=1
    .equ \name, ramptr
    .set ramptr, ramptr+\n
    .endm
    .macro rw name, n=1
    .set ramptr, (ramptr+1) & -2
    .equ \name, ramptr
    .set ramptr, ramptr+2*\n
    .endm
    .macro rl name, n=1
    .set ramptr, (ramptr+1) & -2
    .equ \name, ramptr
    .set ramptr, ramptr+4*\n
    .endm

    .macro reven
    .set ramptr, (ramptr+1) & -2
    .endm

    rw Ticks                            | vertical interrupts since boot
    rw LastTicks
    rl Idle                             | turns of the main loop spent waiting for the blank, 62 cycles each: the time left over
    rb VFlag
    rb State                            | 0 title, 1 play, 2 defeat, 3 witness, 4 attract, 5 results, 6 character select
    rw StateT                           | frames in this state
    rb Pad                              | pressed now: D C B A R L D U
    rb PadPrev
    rb PadEdge
    rb Sys                              | bit 0 start
    rb SysPrev
    rb SysEdge
    rb ShadowOn                         | flush sprite shadows when set
    rb PalReq                           | arena palette set wanted + 1, 0 = none
    rb PalMode                          | arena palette set on screen
    rb MsgDrawn
    rl Magic                            | 'LAST' once booted, for the harness
    rl CycFrame                         | master cycles per video frame (p.7)
    rb SndHead
    rb SndTail
    rb SndQ, 8
    rw HudVit                           | last drawn values, -1 forces a redraw
    rw HudSan
    rw HudSoul
    rl HudScore
    rw HudSec
    rw HudWeapon
    rw HudRite
    rl QPtr                             | next free word of the VRAM queue
    rb Won                              | the run that just ended reached 20:00
    rb SelGo                            | character select: frames since the choice was made, 0 = not yet
    rb SelD0                            | the picture + 1 each figure shows, bit 7 set when dimmed
    rb SelD1
    rb BestPg                           | the bestiary's page, 0..7, kept between visits
    rb RankNew                          | the place the run just ended took in the table, 1..8, or 0
    rb RankI
    rb Gallery                          | the 20:00 scene is being watched again from the bestiary
    rb SeenWas                          | 20:00 had been reached before this showing: it may be skipped
    rb SeedHold                         | frames up or down has been held on the select screen
    reven
    rw RankRow
    rw RankP
    reven
    .equ GameStart, ramptr              | everything from here is cleared for a new run
    rl StepAcc                          | master cycles towards the next 1/60 s step
    rw SubSec                           | steps into the current second
    rw Seconds                          | elapsed whole seconds of the run
    rw Overruns                         | frames where more than two steps were due
    rw Dropped                          | frames whose work took longer than a frame
    rl Tick                             | simulation steps of the run
    rl RngDir                           | director stream
    rl RngDrop                          | drop stream
    rl RngFx                            | spread and sparks
    rl Score
    rw Vit                              | 0..25600, 8.8 fixed
    rw San
    rw Soul
    rw DrainAcc
    rw Mult                             | score multiplier in twentieths
    rl PlayerX                          | pixels << 8, feet centre
    rl PlayerY
    rw FireCd                           | 1/256 steps until the next shot
    rw PulseX
    rw PulseY
    rw WardT
    rw AnimT
    rw Kills
    rw Relics
    rw PlayerDrawn
    rw PlayerAttr
    rw Credit                           | spawn credit, 8.8
    rw DirT                             | steps into the 15 second block
    rw Block                            | 15 second blocks so far
    rw MsgT
    rb MsgId
    rb Band                             | sanity band 0..4
    rb Facing                           | 0..7: U UR R DR D DL L UL
    rb MoveDir                          | same, or -1
    rb DashDir
    rb DashT
    rb DashCd
    rb FireFlash
    rb Invuln
    rb RiteCd
    rb SwapCd
    rb Weapon                           | 0 Webley, 1 Thompson, 2 shotgun, 3 Elder Sign Projector, 4 Mi-Go Resonator, 5 Black Flame
    rb WLevel
    rb PulseT
    rb FlaskCnt
    rb WardCnt
    rb ChalCnt
    rb Chapter                          | 0 Innsmouth, 1 Miskatonic, 2 Antarctica, 3 Dreamlands, 4 R'lyeh
    rb Pool3                            | third strips handed out this frame
    rb EliteOn                          | the Star-spawn's half is in use this frame
    rb GateIn                           | standing in a gate: it will not take him again until he steps out
    rb ArenaReq                         | set: load the chapter's arena in the next blank
    rb FadeDark                         | eighths taken off the arena's and the game's palettes: 0 none, 8 black
    rb FadeReq                          | bits 1 and 2: load the first and second half of the game's palettes
    rb HudLow                           | which meters' names are lit white just now, bits 0 to 2
    rw ChapT                            | steps left of the change from one chapter to the next
    rb SoulLow                          | soul has been under 20 and not yet back over 30: said once
    rb GrowOn                           | a growth is up: shots look for it
    rb HowPg                            | the attract page shown: 0 the controls, 1 what to pick up
    rb Rite                             | the rite on C: 0 Elder Pulse, 1 Hand, 2 Eye, 3 Necronomicon
    rb RiteNow                          | the one being shown
    rb RiteT                            | steps of its show left
    rb CastT                            | steps he holds the casting pose
    rb KneelT                           | steps he kneels over the book
    rb FlameT                           | the Black Flame's picture clock, 0 = out
    rb EndT                             | 20:00: steps he stands looking up before the Dreamer
    rb WDrop                            | long guns dropped so far
    rb RDrop                            | rites dropped so far
    reven
    rw RiteX                            | the Hand's foot, the Eye's centre, or where he knelt
    rw RiteY
    reven
    rl SolidPtr                         | the chapter's wall map
    rb MRings, N_MRING*R_SIZE
    rb Enemies, N_ENEMY*E_SIZE
    rb PShots, N_PSHOT*S_SIZE
    rb EShots, N_ESHOT*S_SIZE
    rb Picks, N_PICK*P_SIZE
    rb Teles, N_TELE*P_SIZE
    rb Parts, N_PART*P_SIZE
    rb Tents, N_TENT*TN_SIZE
    rw LaneT                            | R'lyeh: steps since the last lane of tentacles
    rw StormW                           | steps since the last bolt
    rw StormT                           | a bolt: steps left, the mark shown throughout, it strikes at 8
    rw StormX
    rw StormY
    rb Waves, N_WAVE*W_SIZE
    reven
    rb Sym, S_SIZE                      | the Symbiote in flight: S_ON 1 going out, 2 coming back
    rb SymT                             | steps of its way out left
    rb SymBk                            | it has struck once on the way back
    rb Safe                             | nothing can hurt him this step: the Silver Key, or inside a sanctuary
    rb Sanct                            | inside a sanctuary: no drain either
    rb SlowNow                          | the Dreamstone: enemies miss this step
    rb LastR                            | he carries the Last Rites
    rb HeartN                           | vitality the Heart may still give
    rb XDrop                            | lesser relics dropped so far
    rb TideIn                           | he stands in the tide
    rb Arena                            | the picture on the floor: the chapter, or 5 for the reading room turned inside out
    rb FDrop                            | false relics dropped so far
    rb HDrop                            | hidden relics dropped so far
    rb HideF                            | the relic DropPick places next is a hidden one
    reven
    rw AmuT                             | six clocks in a row (RelicStep): the Amulet waits for a hit on the mind,
    rw KeyT                             | the Silver Key,
    rw CandT                            | the Black Candle's sanctuary,
    rw SlowT                            | the Dreamstone,
    rw ManuT                            | the Yellow Manuscript,
    rw HeartT                           | the Heart of the Shoggoth
    rw CandX
    rw CandY
    rw TideT                            | Innsmouth's tide: steps of this pulse left
    rw TideX                            | how far in it reaches, 0..56 px
    rw TideDrawn                        | its picture + 1
    rw SymDrawn
    rw MaskT                            | Miskatonic: steps the mask is still up
    rw MaskDrawn                        | its picture + 1
    rw BreathT                          | steps until the wave that follows an emptied arena
    rw WaveNow                          | this spawn request is a block's wave, not a top-up
    rw VisT                             | Azathoth's vision: steps left, nothing else moving
    rw VisSeen                          | it has taken its sanity this run
    rw RunMet                           | met this run: bits 0..7 the bestiary's pages, 8 Azathoth
    rw RunSeed                          | the seed this run was started with, 0 = none
    rb Paused
    rb LowMus                           | the music is in its low sanity take
    reven
    rb Grows, N_GROW*G_SIZE
    rb GridHead, 280                    | first enemy in each 16 px cell, 0xFF none (walls use an 8 px map in ROM)
    rb GridNext, N_ENEMY
    reven
    rw Scb3S, SPR_END+2                 | shadow of SCB3 and SCB4, by sprite number
    rw Scb4S, SPR_END+2
    .equ GameEnd, ramptr
    rw Queue, 400                       | VRAM writes for the next blank
    .equ RamEnd, ramptr

| ---------------------------------------------------------------- header
    .section .text.header
    .long   0x0010F300
    .long   0x00C00402
    .long   0x00C00408, 0x00C0040E, 0x00C00414, 0x00C0041A, 0x00C0041A
    .long   0x00C0041A, 0x00C0041A, 0x00C00420, 0x00C00426, 0x00C00426
    .fill   3, 4, 0xFFFFFFFF
    .long   0x00C0042C
    .fill   8, 4, 0xFFFFFFFF
    .long   0x00C00432
    .long   VBlank
    .long   TimerInt
    .long   0
    .fill   4, 4, 0
    .fill   32, 4, 0xFFFFFFFF

    .org    0x100
    .ascii  "NEO-GEO\0"
    .word   0x0AA2                      | NGH number
    .long   0x00100000                  | P ROM size
    .long   SaveBlk                     | backup RAM block
    .word   SAVE_SIZE
    .byte   2                           | no eye-catcher
    .byte   0
    .long   SoftDip, SoftDip, SoftDip
    .word   0x4EF9
    .long   User
    .word   0x4EF9
    .long   PlayerStart
    .word   0x4EF9
    .long   DemoEnd
    .word   0x4EF9
    .long   CoinSound
    .org    0x182, 0xFF
    .long   Security
Security:
    .word   0x7600, 0x4A6D, 0x0A14, 0x6600, 0x003C, 0x206D, 0x0A04, 0x3E2D
    .word   0x0A08, 0x13C0, 0x0030, 0x0001, 0x3210, 0x0C01, 0x00FF, 0x671A
    .word   0x3028, 0x0002, 0xB02D, 0x0ACE, 0x6610, 0x3028, 0x0004, 0xB02D
    .word   0x0ACF, 0x6606, 0xB22D, 0x0AD0, 0x6708, 0x5088, 0x51CF, 0xFFD4
    .word   0x3607, 0x4E75, 0x206D, 0x0A04, 0x3E2D, 0x0A08, 0x3210, 0xE049
    .word   0x0C01, 0x00FF, 0x671A, 0x3010, 0xB02D, 0x0ACE, 0x6612, 0x3028
    .word   0x0002, 0xE048, 0xB02D, 0x0ACF, 0x6606, 0xB22D, 0x0AD0, 0x6708
    .word   0x5888, 0x51CF, 0xFFD8, 0x3607, 0x4E75
SoftDip:
    .ascii  "THE LAST THOUGHT"
    .byte   0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
    .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0

    .text
    .globl  User
User:
    move.b  d0,REG_DIPSW
    tst.b   BIOS_USER_REQUEST
    bne   Main
    jmp     SYSTEM_RETURN
PlayerStart:
DemoEnd:
CoinSound:
    rts

VBlank:
    btst    #7,BIOS_SYSTEM_MODE
    bne   1f
    jmp     SYSTEM_INT1
1:  move.w  #4,REG_IRQACK
    move.b  d0,REG_DIPSW
    addq.w  #1,Ticks
    st      VFlag
    rte

TimerInt:
    move.w  #2,REG_IRQACK
    rte

| ------------------------------------------------------------------ boot
Main:
    move.w  #0x2700,sr
    lea     0x0010F300,sp
    move.w  #7,REG_IRQACK
    move.b  d0,REG_DIPSW
    move.b  d0,REG_CRTFIX
    move.b  d0,REG_PALBANK
    lea     VRAM,a5                     | a5 stays the VRAM port everywhere

    lea     0x100000,a0                 | clear our RAM
    move.w  #(RamEnd-0x100000)/4,d0
1:  clr.l   (a0)+
    dbra    d0,1b
    move.b  d0,REG_DIPSW

    move.w  #SCB2,(a5)                  | every sprite full size
    move.w  #1,4(a5)
    move.w  #511,d0
1:  move.w  #0x0FFF,2(a5)
    dbra    d0,1b
    bsr     HideSprites
    bsr     FixClear

    lea     FixPal,a0                   | palettes 0..15
    lea     PALRAM,a1
    move.w  #255,d0
1:  move.w  (a0)+,(a1)+
    dbra    d0,1b
    move.w  #0x8000,PALRAM+0x1FFE       | backdrop black

    move.l  #405504,CycFrame            | NTSC: 384 x 264 x 4 master cycles (p.2, p.7)
    move.w  REG_LSPCMODE,d0
    btst    #3,d0
    beq   1f
    move.l  #479232,CycFrame            | PAL: 384 x 312 x 4
1:  move.l  #0x4C415354,Magic           | 'LAST'
    lea     Queue,a0
    move.l  a0,QPtr
    bsr     SaveCheck
    bset    #7,BIOS_SYSTEM_MODE
    bsr     TitleInit
    move.w  #0x2000,sr

MainLoop:
    tst.b   VFlag
    bne   1f
    addq.l  #1,Idle
    bra   MainLoop
1:  clr.b   VFlag
    bsr     Flush
    bsr     ReadPad
    addq.w  #1,StateT
    moveq   #0,d0
    move.b  State,d0
    lsl.w   #2,d0
    movea.l StateTab(pc,d0.w),a0
    jsr     (a0)
    bsr     SndFlush
    bra   MainLoop
StateTab:                               | ... 6 character select, 7 the bestiary
    .long   TitleRun, PlayRun, DefeatRun, WitnessRun, AttractRun, ResultsRun, SelectRun, BestRun, RankRun

| ------------------------------------------------------------------ what is kept
| The system ROM gives each game a block of backup RAM and copies it to the address the
| header names before the game starts. docs/neogeo-wiki does not say when it is copied
| back. Measured in FBNeo with the cabinet's system ROM: never, while the game owns the
| vertical blank as this one does. So SavePut writes the block itself, to the place the
| system ROM gave this game (found by its NGH number in the slot table), unlocking the
| backup RAM for the write. Not tried on a real board. A home console has none: there the
| table lasts until power off.
SaveSum:                                | -> d0.w
    lea     SaveBlk,a0
    moveq   #0,d0
    moveq   #SAVE_SIZE/2-1,d1
1:  add.w   (a0)+,d0
    dbra    d1,1b
    sub.w   SV_SUM,d0
    addi.w  #0x4C54,d0
    rts
SaveCheck:
    cmpi.l  #0x4C543031,SV_MAGIC
    bne   1f
    bsr   SaveSum
    cmp.w   SV_SUM,d0
    bne   1f
    andi.b  #1,Hero
    cmpi.w  #9999,Seed
    bls   9f
1:  lea     SaveBlk,a0                  | nothing kept, or not ours: an empty table
    moveq   #SAVE_SIZE/2-1,d1
2:  clr.w   (a0)+
    dbra    d1,2b
    move.l  #0x4C543031,SV_MAGIC
    bsr   SaveSum
    move.w  d0,SV_SUM
9:  rts
SavePut:
    bsr   SaveSum
    move.w  d0,SV_SUM
    tst.b   BIOS_MVS_FLAG
    beq   9f
    lea     BRAM_SLOTS,a0
    moveq   #7,d1
1:  cmpi.w  #NGH,(a0)
    beq   2f
    addq.l  #4,a0
    dbra    d1,1b
    rts
2:  moveq   #0,d0
    move.w  2(a0),d0
    cmpi.w  #7,d0
    bhi   9f
    moveq   #12,d1
    lsl.l   d1,d0
    lea     BRAM_DATA,a1
    adda.l  d0,a1
    lea     SaveBlk,a0
    move.b  d0,REG_SRAMUNLOCK
    moveq   #SAVE_SIZE/2-1,d1
3:  move.w  (a0)+,(a1)+
    dbra    d1,3b
    move.b  d0,REG_SRAMLOCK
9:  rts

| The run that just ended takes its place in the table: a run that reached 20:00 first,
| then the longer, then the higher score (p.6).
RankAdd:
    clr.b   RankNew
    moveq   #0,d4
    tst.b   Won
    sne     d4
    andi.w  #1,d4
    move.w  Seconds,d5
    move.l  Score,d6
    tst.w   d5
    bne   0f
    tst.l   d6
    beq     SavePut
0:  lea     Ranks,a0
    moveq   #0,d7
1:  cmp.b   RK_WON(a0),d4
    bhi   3f
    bcs   2f
    cmp.w   RK_SEC(a0),d5
    bhi   3f
    bcs   2f
    cmp.l   RK_SCORE(a0),d6
    bhi   3f
2:  lea     RK_SIZE(a0),a0
    addq.w  #1,d7
    cmpi.w  #N_RANK,d7
    bne   1b
    bra     SavePut
3:  lea     Ranks+(N_RANK-1)*RK_SIZE,a1
4:  cmpa.l  a0,a1
    bls   5f
    move.l  -RK_SIZE(a1),(a1)
    move.l  4-RK_SIZE(a1),4(a1)
    move.l  8-RK_SIZE(a1),8(a1)
    lea     -RK_SIZE(a1),a1
    bra   4b
5:  move.b  d4,RK_WON(a0)
    move.b  Hero,RK_HERO(a0)
    move.w  d5,RK_SEC(a0)
    move.l  d6,RK_SCORE(a0)
    move.w  RunSeed,RK_SEED(a0)
    clr.w   10(a0)
    addq.b  #1,d7
    move.b  d7,RankNew
    bra     SavePut

| ------------------------------------------------------------------ rankings (state 8)
| The pitch's "rankings". Shown after the results when the run took a place (its row in
| amber), and in the attract loop after the controls. The layout is mine.
RankInit:
    bsr     PlateShow
    move.b  #8,State
    lea     RankTab,a1
    bsr     PrintTab
    lea     Ranks,a2
    clr.b   RankI
1:  moveq   #0,d0
    move.b  RankI,d0
    move.w  d0,d1
    add.w   d1,d1
    addi.w  #9,d1
    move.w  d1,RankRow
    clr.w   RankP
    addq.b  #1,d0
    cmp.b   RankNew,d0
    bne   2f
    move.w  #0x1000,RankP
2:  moveq   #0,d3
    move.b  d0,d3
    moveq   #1,d4
    moveq   #4,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     PrintDec
    lea     TxtRankNo,a0
    tst.w   RK_SEC(a2)
    bne   3f
    tst.l   RK_SCORE(a2)
    bne   3f
    moveq   #6,d0
    move.w  RankRow,d1
    move.w  #0x6000,d2
    bsr     Print
    bra   6f
3:  lea     TxtSel1+4,a0
    tst.b   RK_HERO(a2)
    beq   4f
    lea     TxtSel2+4,a0
4:  moveq   #6,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     Print
    moveq   #0,d3                       | how long it lasted; a run that saw him has it in amber
    move.w  RK_SEC(a2),d3
    divu    #60,d3
    move.l  d3,d6
    andi.l  #0xFFFF,d3
    tst.b   RK_WON(a2)
    beq   41f
    move.w  #0x1000,RankP
41: moveq   #2,d4
    moveq   #17,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     PrintDec
    lea     TxtColon,a0
    moveq   #19,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     Print
    swap    d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #2,d4
    moveq   #20,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     PrintDec
    move.l  RK_SCORE(a2),d6
    cmpi.l  #99999999,d6
    bls   5f
    move.l  #99999999,d6
5:  divu    #10000,d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #24,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     PrintDec
    swap    d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #28,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     PrintDec
    moveq   #0,d3
    move.w  RK_SEED(a2),d3
    beq   6f
    moveq   #4,d4
    moveq   #33,d0
    move.w  RankRow,d1
    move.w  RankP,d2
    bsr     PrintDec
6:  lea     RK_SIZE(a2),a2
    addq.b  #1,RankI
    cmpi.b  #N_RANK,RankI
    bne   1b
    rts
RankRun:
    cmpi.w  #40,StateT
    bcs   9f
    move.b  PadEdge,d0
    andi.b  #0xF0,d0
    bne   1f
    btst    #0,SysEdge
    bne   1f
    cmpi.w  #600,StateT
    bcs   9f
    tst.b   RankNew                     | left alone: the title
    beq     TitleShow
    clr.b   RankNew
    bra     TitleInit
1:  tst.b   RankNew                     | a button: the title after a run, a new run from the attract loop
    beq     SelectInit
    clr.b   RankNew
    bra     TitleInit
9:  rts

ReadPad:
    move.b  Pad,PadPrev
    move.b  REG_P1CNT,d0
    not.b   d0
    move.b  d0,Pad
    move.b  PadPrev,d1
    not.b   d1
    and.b   d0,d1
    move.b  d1,PadEdge
    move.b  Sys,SysPrev
    move.b  REG_STATUS_B,d0
    not.b   d0
    andi.b  #1,d0
    move.b  d0,Sys
    move.b  SysPrev,d1
    not.b   d1
    and.b   d0,d1
    move.b  d1,SysEdge
    rts

| ------------------------------------------------------------------ sound
| d0 = command for the Z80; one goes out each frame (p.12: bounded queue)
SndPut:
    movem.l d1-d2/a0,-(sp)
    moveq   #0,d1
    move.b  SndHead,d1
    lea     SndQ,a0
    cmp.b   SndTail,d1
    beq   1f
    move.w  d1,d2                       | the same command already waiting last? skip
    subq.w  #1,d2
    andi.w  #7,d2
    cmp.b   (a0,d2.w),d0
    beq   2f
1:  move.b  d0,(a0,d1.w)
    addq.b  #1,d1
    andi.b  #7,d1
    cmp.b   SndTail,d1                  | full: drop it
    beq   2f
    move.b  d1,SndHead
2:  movem.l (sp)+,d1-d2/a0
    rts

SndFlush:
    moveq   #0,d1
    move.b  SndTail,d1
    cmp.b   SndHead,d1
    beq   1f
    lea     SndQ,a0
    move.b  (a0,d1.w),REG_SOUND
    addq.b  #1,d1
    andi.b  #7,d1
    move.b  d1,SndTail
1:  rts

| ------------------------------------------------------------------ video
HideSprites:
    move.w  #SCB3,(a5)
    move.w  #1,4(a5)
    move.w  #383,d0
1:  move.w  #0,2(a5)
    dbra    d0,1b
    move.b  d0,REG_DIPSW
    rts

FixClear:
    move.w  #FIXMAP,(a5)
    move.w  #1,4(a5)
    move.w  #1279,d0
1:  move.w  #0x0020,2(a5)
    dbra    d0,1b
    rts

| a0 = palette words, a1 = palette RAM address, d0 = number of palettes
LoadPals:
    lsl.w   #4,d0
    subq.w  #1,d0
1:  move.w  (a0)+,(a1)+
    dbra    d0,1b
    move.b  d0,REG_DIPSW
    rts

| As LoadPals, with FadeDark eighths taken off every colour (Leon, 7 Dec 2026: "The
| transistion between locations is jsut a flip. need some fade out, stage 2, fade in").
| The palettes are all in ROM, so a fade is the same load at eight strengths. A colour is
| three fields of four bits; halves, quarters and eighths of all three at once are shifts
| and masks, and no sum or difference of them carries from one field into the next. The
| low bits and the dark bit are dropped until the load at full strength.
    .macro dimloop
782: move.w (a0)+,d2
    andi.w  #0x0FFF,d2
    .endm
LoadPalsDim:
    moveq   #0,d1
    move.b  FadeDark,d1
    beq     LoadPals
    movem.l d2-d3/a2,-(sp)
    lsl.w   #4,d0
    subq.w  #1,d0
    lsl.w   #2,d1
    lea     DimTab-4(pc),a2
    movea.l (a2,d1.w),a2
    jmp     (a2)
DimTab:
    .long   Dim1, Dim2, Dim3, Dim4, Dim5, Dim6, Dim7, Dim8
Dim1:                                   | seven eighths: all of it less an eighth
    dimloop
    move.w  d2,d3
    lsr.w   #3,d3
    andi.w  #0x0111,d3
    sub.w   d3,d2
    move.w  d2,(a1)+
    dbra    d0,782b
    bra   DimEnd
Dim2:                                   | three quarters
    dimloop
    move.w  d2,d3
    lsr.w   #2,d3
    andi.w  #0x0333,d3
    sub.w   d3,d2
    move.w  d2,(a1)+
    dbra    d0,782b
    bra   DimEnd
Dim3:                                   | five eighths: a half and an eighth
    dimloop
    lsr.w   #1,d2
    move.w  d2,d3
    andi.w  #0x0777,d2
    lsr.w   #2,d3
    andi.w  #0x0111,d3
    add.w   d3,d2
    move.w  d2,(a1)+
    dbra    d0,782b
    bra   DimEnd
Dim4:                                   | a half
    dimloop
    lsr.w   #1,d2
    andi.w  #0x0777,d2
    move.w  d2,(a1)+
    dbra    d0,782b
    bra   DimEnd
Dim5:                                   | three eighths: a quarter and an eighth
    dimloop
    lsr.w   #2,d2
    move.w  d2,d3
    andi.w  #0x0333,d2
    lsr.w   #1,d3
    andi.w  #0x0111,d3
    add.w   d3,d2
    move.w  d2,(a1)+
    dbra    d0,782b
    bra   DimEnd
Dim6:                                   | a quarter
    dimloop
    lsr.w   #2,d2
    andi.w  #0x0333,d2
    move.w  d2,(a1)+
    dbra    d0,782b
    bra   DimEnd
Dim7:                                   | an eighth
    dimloop
    lsr.w   #3,d2
    andi.w  #0x0111,d2
    move.w  d2,(a1)+
    dbra    d0,782b
    bra   DimEnd
Dim8:                                   | black
783: clr.w  (a1)+
    dbra    d0,783b
DimEnd:
    move.b  d0,REG_DIPSW
    movem.l (sp)+,d2-d3/a2
    rts

| a0 = map (tile, attribute pairs, strip by strip), d0 = strips, d1 = first sprite,
| d2 = x of the first strip. Each strip is 14 tiles tall and starts at y = 0.
LoadPicture:
    movem.l d3-d7,-(sp)
    move.w  #1,4(a5)
    move.w  d0,d7
    subq.w  #1,d7
    move.w  d1,d6
1:  move.w  d6,d3
    lsl.w   #6,d3
    move.w  d3,(a5)                     | this sprite's tile map
    moveq   #27,d5
2:  move.w  (a0)+,2(a5)
    dbra    d5,2b
    moveq   #35,d5                      | rows 14..31 empty
3:  move.w  #0,2(a5)
    dbra    d5,3b
    addq.w  #1,d6
    dbra    d7,1b
    move.b  d0,REG_DIPSW
    move.w  d1,d3
    addi.w  #SCB3,d3
    move.w  d3,(a5)
    move.w  #(496<<7)+14,2(a5)          | first strip: y 0, 14 tiles
    move.w  d0,d7
    subq.w  #2,d7
4:  move.w  #0x004E,2(a5)               | the rest stick to it
    dbra    d7,4b
    move.w  d1,d3
    addi.w  #SCB4,d3
    move.w  d3,(a5)
    lsl.w   #7,d2
    move.w  d2,2(a5)
    movem.l (sp)+,d3-d7
    rts

| Runs right after the vertical interrupt: everything staged last frame goes to VRAM.
Flush:
    move.w  #1,4(a5)
    tst.b   ArenaReq                    | a new chapter: its picture, then its palettes
    beq   0f
    clr.b   ArenaReq
    moveq   #0,d0
    move.b  Arena,d0
    lsl.w   #2,d0
    lea     ChapMap,a0
    movea.l (a0,d0.w),a0
    moveq   #20,d0
    moveq   #SPR_ARENA,d1
    moveq   #0,d2
    bsr     LoadPicture
    move.b  PalMode,d0
    addq.b  #1,d0
    move.b  d0,PalReq
0:  tst.b   PalReq
    beq   1f
    moveq   #0,d0
    move.b  PalReq,d0
    subq.w  #1,d0
    move.b  d0,PalMode
    clr.b   PalReq
    moveq   #0,d1                       | three sets a picture
    move.b  Arena,d1
    add.w   d1,d0
    add.w   d1,d0
    add.w   d1,d0
    lsl.w   #2,d0
    lea     ArenaPalTab,a0
    movea.l (a0,d0.w),a0
    lea     PALRAM+16*32,a1
    moveq   #32,d0
    bsr     LoadPalsDim
1:  tst.b   FadeReq                     | the chapter change's fade: the game's palettes, a half a blank
    beq   781f
    btst    #1,FadeReq
    beq   779f
    lea     GamePal,a0
    lea     PALRAM+48*32,a1
    moveq   #GAME_PALS/2,d0
    bsr     LoadPalsDim
779: btst   #2,FadeReq
    beq   780f
    lea     GamePal+(GAME_PALS/2)*32,a0
    lea     PALRAM+(48+GAME_PALS/2)*32,a1
    moveq   #GAME_PALS-GAME_PALS/2,d0
    bsr     LoadPalsDim
780: clr.b  FadeReq
781: tst.b  ShadowOn
    beq   4f
    move.w  #SCB3+SPR_DYN,(a5)
    tst.w   VisT                        | Azathoth's vision: nothing on screen but the picture
    beq   755f
    move.w  #SPR_END-SPR_DYN-1,d0
756: move.w #0,2(a5)
    dbra    d0,756b
    bra   4f
755: lea    Scb3S+SPR_DYN*2,a0
    move.w  #SPR_END-SPR_DYN-1,d0
2:  move.w  (a0)+,2(a5)
    dbra    d0,2b
    move.w  #SCB4+SPR_DYN,(a5)
    lea     Scb4S+SPR_DYN*2,a0
    move.w  #SPR_END-SPR_DYN-1,d0
3:  move.w  (a0)+,2(a5)
    dbra    d0,3b
4:  lea     Queue,a0                    | queued writes: address, count - 1, words
    movea.l QPtr,a1
5:  cmpa.l  a1,a0
    bcc   7f
    move.w  (a0)+,(a5)
    move.w  (a0)+,d0
6:  move.w  (a0)+,2(a5)
    dbra    d0,6b
    bra   5b
7:  lea     Queue,a0
    move.l  a0,QPtr
    tst.b   ShadowOn
    beq   8f
    bsr     HudUpdate
8:  rts
ArenaPalTab:
    .long   ArenaPal0, ArenaPal1, ArenaPal2, Arena2Pal0, Arena2Pal1, Arena2Pal2
    .long   Arena3Pal0, Arena3Pal1, Arena3Pal2, Arena4Pal0, Arena4Pal1, Arena4Pal2
    .long   Arena5Pal0, Arena5Pal1, Arena5Pal2, Arena6Pal0, Arena6Pal1, Arena6Pal2
    .long   Arena7Pal0, Arena7Pal1, Arena7Pal2
ChapMap:
    .long   ArenaMap, ArenaMap2, ArenaMap3, ArenaMap4, ArenaMap5, ArenaMap6, ArenaMap7
ChapSolid:
    .long   ArenaSolid, ArenaSolid2, ArenaSolid3, ArenaSolid4, ArenaSolid5, ArenaSolid6

| a0 = text ending in 0, d0 = column, d1 = row, d2 = palette << 12
Print:
    lsl.w   #5,d0
    add.w   d1,d0
    addi.w  #FIXMAP,d0
    move.w  d0,(a5)
    move.w  #32,4(a5)
1:  moveq   #0,d3
    move.b  (a0)+,d3
    beq   2f
    or.w    d2,d3
    move.w  d3,2(a5)
    bra   1b
2:  move.w  #1,4(a5)
    rts

| d3 = value 0..9999, d4 = digits to show (1..4), d0 = column, d1 = row, d2 = palette << 12
PrintDec:
    lsl.w   #5,d0
    add.w   d1,d0
    addi.w  #FIXMAP,d0
    move.w  d4,d5                       | start at the last digit and walk left
    subq.w  #1,d5
    lsl.w   #5,d5
    add.w   d5,d0
    move.w  #-32,4(a5)
    move.w  d0,(a5)
    andi.l  #0xFFFF,d3
    subq.w  #1,d4
1:  divu    #10,d3
    swap    d3
    addi.w  #0x30,d3
    or.w    d2,d3
    move.w  d3,2(a5)
    clr.w   d3
    swap    d3
    dbra    d4,1b
    move.w  #1,4(a5)
    rts

| ------------------------------------------------------------------ HUD (fix rows 2..4)
HudInit:
    clr.b   HudLow
    lea     TxtVit,a0
    moveq   #2,d0
    moveq   #2,d1
    move.w  #0x3000,d2
    bsr     Print
    lea     TxtSan,a0
    moveq   #14,d0
    moveq   #2,d1
    move.w  #0x2000,d2
    bsr     Print
    lea     TxtSol,a0
    moveq   #26,d0
    moveq   #2,d1
    move.w  #0x4000,d2
    bsr     Print
    lea     TxtScore,a0
    moveq   #2,d0
    moveq   #3,d1
    move.w  #0x6000,d2
    bsr     Print
    lea     TxtTime,a0
    moveq   #18,d0
    moveq   #3,d1
    move.w  #0x6000,d2
    bsr     Print
    moveq   #-1,d0
    move.w  d0,HudVit
    move.w  d0,HudSan
    move.w  d0,HudSoul
    move.l  d0,HudScore
    move.w  d0,HudSec
    move.w  d0,HudWeapon
    move.w  d0,HudRite
    st      MsgDrawn
    rts

| d3 = meter value 0..25600, d0 = column, d2 = palette << 12, a1 = last drawn pixel count
HudBar:
    andi.l  #0xFFFF,d3
    addi.l  #399,d3                     | round up, so a sliver shows until zero
    divu    #400,d3                     | 0..64 pixels
    cmp.w   (a1),d3
    beq   3f
    move.w  d3,(a1)
    lsl.w   #5,d0
    addi.w  #FIXMAP+2,d0
    move.w  d0,(a5)
    move.w  #32,4(a5)
    moveq   #7,d4
1:  move.w  d3,d5
    cmpi.w  #8,d5
    bls   2f
    moveq   #8,d5
2:  sub.w   d5,d3
    addi.w  #0x80,d5
    or.w    d2,d5
    move.w  d5,2(a5)
    dbra    d4,1b
    move.w  #1,4(a5)
3:  rts

HudUpdate:
    move.w  Vit,d3
    moveq   #5,d0
    move.w  #0x3000,d2
    lea     HudVit,a1
    bsr   HudBar
    move.w  San,d3
    moveq   #17,d0
    move.w  #0x2000,d2
    lea     HudSan,a1
    bsr   HudBar
    move.w  Soul,d3
    moveq   #29,d0
    move.w  #0x4000,d2
    lea     HudSoul,a1
    bsr   HudBar

    moveq   #0,d6                       | a meter under a quarter: its name blinks white, four
    btst    #3,Ticks+1                  | times a second (mine; Leon watched one bar and lost
    beq   788f                          | the run to another)
    cmpi.w  #MAXRES/4,Vit
    bcc   785f
    bset    #0,d6
785: cmpi.w #MAXRES/4,San
    bcc   786f
    bset    #1,d6
786: cmpi.w #MAXRES/4,Soul
    bcc   788f
    bset    #2,d6
788: cmp.b  HudLow,d6
    beq   792f
    move.b  d6,HudLow
    lea     TxtVit,a0
    moveq   #2,d0
    move.w  #0x3000,d2
    btst    #0,d6
    beq   789f
    moveq   #0,d2
789: moveq  #2,d1
    bsr     Print
    lea     TxtSan,a0
    moveq   #14,d0
    move.w  #0x2000,d2
    btst    #1,d6
    beq   790f
    moveq   #0,d2
790: moveq  #2,d1
    bsr     Print
    lea     TxtSol,a0
    moveq   #26,d0
    move.w  #0x4000,d2
    btst    #2,d6
    beq   791f
    moveq   #0,d2
791: moveq  #2,d1
    bsr     Print
792:
    move.l  Score,d0
    cmp.l   HudScore,d0
    beq   1f
    move.l  d0,HudScore
    cmpi.l  #99999999,d0
    bls   2f
    move.l  #99999999,d0
2:  divu    #10000,d0                   | high four digits, low four in the remainder
    move.l  d0,d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #8,d0
    moveq   #3,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    swap    d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #12,d0
    moveq   #3,d1
    move.w  #0x1000,d2
    bsr     PrintDec
1:
    move.w  Seconds,d0
    cmp.w   HudSec,d0
    beq   1f
    move.w  d0,HudSec
    moveq   #23,d0
    moveq   #3,d1
    bsr     PrintClock
1:
    moveq   #0,d0
    move.b  Weapon,d0
    cmp.w   HudWeapon,d0
    beq   1f
    move.w  d0,HudWeapon
    mulu    #9,d0
    lea     TxtWeapons,a0
    adda.w  d0,a0
    moveq   #30,d0
    moveq   #3,d1
    move.w  #0x1000,d2
    bsr     Print
1:
    moveq   #0,d0                       | the rite on C and its price, bottom left
    move.b  Rite,d0
    cmp.w   HudRite,d0
    beq   1f
    move.w  d0,HudRite
    mulu    #14,d0
    lea     TxtRites,a0
    adda.w  d0,a0
    moveq   #2,d0
    moveq   #29,d1
    move.w  #0x4000,d2
    bsr     Print
1:
    move.b  MsgId,d0
    cmp.b   MsgDrawn,d0
    beq   1f
    move.b  d0,MsgDrawn
    andi.w  #63,d0
    lsl.w   #2,d0
    lea     MsgTab,a0
    movea.l (a0,d0.w),a0
    moveq   #0,d2
    move.b  (a0)+,d2                    | first byte: palette
    ror.w   #4,d2
    moveq   #8,d0
    moveq   #4,d1
    bsr     Print
1:  rts

| Seconds as MM:SS at column d0, row d1
PrintClock:
    move.w  d0,d7
    swap    d7
    move.w  d1,d7
    moveq   #0,d3
    move.w  Seconds,d3
    divu    #60,d3
    move.l  d3,d6
    andi.l  #0xFFFF,d3
    moveq   #2,d4
    move.w  #0x1000,d2
    bsr     PrintDec
    lea     TxtColon,a0
    move.w  d7,d1
    swap    d7
    move.w  d7,d0
    addq.w  #2,d0
    move.w  #0x1000,d2
    bsr     Print
    move.w  d7,d0
    addq.w  #3,d0
    swap    d7
    move.w  d7,d1
    swap    d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #2,d4
    move.w  #0x1000,d2
    bra     PrintDec

| ------------------------------------------------------------------ title
TitleInit:
    bsr   TitleShow
    moveq   #0x14,d0                    | the ending leaves the music turned down
    bsr     SndPut
    moveq   #0x10,d0
    bra     SndPut
TitleShow:
    clr.b   ShadowOn
    clr.b   State
    clr.w   StateT
    bsr     HideSprites
    bsr     FixClear
    lea     TitlePal,a0
    lea     PALRAM+16*32,a1
    move.w  #TITLE_PALS,d0
    bsr     LoadPals
    lea     TitleMap,a0
    moveq   #TITLE_STRIPS,d0
    moveq   #SPR_ARENA,d1
    moveq   #8,d2
    bsr     LoadPicture
    lea     TitleTab,a1                 | what B and C do, over the quay (Leon, 7 Dec 2026: he
    bra     PrintTab                    | could not find the bestiary or the controls)

| Left alone for ten seconds the title gives way to the controls (p.3: "attract
| mode teaches the controls"), and that to the title again; the music plays on.
TitleRun:
    cmpi.w  #30,StateT
    bcs   1f
    btst    #4,PadEdge
    bne   2f
    btst    #0,SysEdge
    bne   2f
    btst    #5,PadEdge                  | B: the bestiary
    bne     BestInit
    btst    #6,PadEdge                  | C: the controls, without the wait
    bne     AttractInit
    cmpi.w  #600,StateT
    bcc     AttractInit
1:  rts
2:  bra     SelectInit

| ------------------------------------------------------------------ the bestiary (state 7)
| Leon's eight portraits, one a page, with a name and six lines. A page is a dark shape
| until a run since power on has met its creature. The layout and the words are mine.
    .equ BEST_X, 36                     | the portrait's 96 x 112 cell: sprite x of its left, y of its top
    .equ BEST_Y, 48
BestInit:
    bsr   PlateShow
    move.b  #7,State
    lea     BestTab,a1
    bsr   PrintTab
    move.w  #1,4(a5)
    move.w  #SCB2+SPR_SEL,(a5)
    moveq   #5,d0
1:  move.w  #0x0FFF,2(a5)
    dbra    d0,1b
    move.w  #SCB3+SPR_SEL,(a5)
    move.w  #((496-BEST_Y)<<7)+7,2(a5)
    moveq   #4,d0
2:  move.w  #0x0040,2(a5)
    dbra    d0,2b
    move.w  #SCB4+SPR_SEL,(a5)
    move.w  #BEST_X<<7,2(a5)
    bsr   BestDraw
    moveq   #0x24,d0
    bra     SndPut
BestRun:
    cmpi.w  #20,StateT
    bcs   9f
    move.b  PadEdge,d0
    btst    #2,d0
    beq   1f
    subq.b  #1,BestPg
    bpl   3f
    move.b  #11,BestPg
    bra   3f
1:  btst    #3,d0
    beq   2f
    addq.b  #1,BestPg
    cmpi.b  #12,BestPg
    bcs   3f
    clr.b   BestPg
3:  move.w  #20,StateT                  | a page turned: the wait to go back starts again
    moveq   #0x25,d0
    bsr     SndPut
    bra   BestDraw
2:  btst    #6,d0                       | C on his page, once a run has seen him: the scene again
    beq   21f
    cmpi.b  #7,BestPg
    bne   21f
    tst.b   Seen
    bne     GalleryInit
21: andi.b  #0x30,d0                    | A or B, start, or a minute left alone: the title
    bne   4f
    btst    #0,SysEdge
    bne   4f
    cmpi.w  #3600,StateT
    bcs   9f
4:  bra     TitleShow
9:  rts
BestDraw:
    moveq   #0,d6
    move.b  BestPg,d6
    moveq   #0,d1
    lea     PgBit(pc),a0
    move.b  (a0,d6.w),d1
    move.w  Met,d0
    btst    d1,d0
    sne     d5                          | met: its colours and its words
    lea     PALRAM+BEST_PAL*32,a1
    tst.b   d5
    beq   2f
    move.w  d6,d0
    lsl.w   #8,d0                       | eight palettes a page
    lea     BestPal,a0
    adda.w  d0,a0
    moveq   #8,d0
    bsr     LoadPals
    bra   4f
2:  moveq   #7,d0                       | not met: every colour the same dark one
21: move.w  #0x8000,(a1)+
    moveq   #14,d1
22: move.w  #BEST_DARK,(a1)+
    dbra    d1,22b
    dbra    d0,21b
4:  move.w  d6,d0                       | six strips of seven tiles
    mulu    #6*7*4,d0
    lea     BestMap,a0
    adda.l  d0,a0
    move.w  #1,4(a5)
    moveq   #SPR_SEL,d1
    moveq   #5,d2
5:  move.w  d1,d0
    lsl.w   #6,d0
    move.w  d0,(a5)
    moveq   #13,d3
6:  move.w  (a0)+,2(a5)
    dbra    d3,6b
    addq.w  #1,d1
    dbra    d2,5b
    move.w  d6,d0                       | the name, then six lines: the ninth block of words
    cmpi.w  #8,d0                       | is the page not yet met, the four presences follow
    bcs   61f
    addq.w  #1,d0
61: tst.b   d5
    bne   7f
    moveq   #8,d0
7:  mulu    #7*19,d0
    lea     BestTxt,a4
    adda.l  d0,a4
    movea.l a4,a0
    moveq   #18,d0
    moveq   #8,d1
    move.w  #0x1000,d2
    bsr     Print
    moveq   #0,d7
8:  lea     19(a4),a4
    movea.l a4,a0
    moveq   #18,d0
    move.w  d7,d1                       | a line every other row
    add.w   d1,d1
    addi.w  #10,d1
    moveq   #0,d2
    bsr     Print
    addq.w  #1,d7
    cmpi.w  #6,d7
    bne   8b
    moveq   #0,d3
    move.b  BestPg,d3
    addq.w  #1,d3
    moveq   #2,d4
    moveq   #23,d0
    moveq   #22,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    cmpi.b  #7,BestPg                   | his page, once a run has seen him: the way to the scene,
    bne   9f                            | on the line his words leave empty
    tst.b   Seen
    beq   9f
    lea     TxtBest3,a0
    moveq   #18,d0
    moveq   #20,d1
    move.w  #0x1000,d2
    bra     Print
9:  rts

PgBit:  .byte   0, 1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 8        | Meet's number for each page
    .even
| Leon's plate (v3/plate-words.png) behind words on the fix layer.
PlateShow:
    clr.b   ShadowOn
    clr.w   StateT
    bsr     HideSprites
    bsr     FixClear
    lea     PlatePal,a0
    lea     PALRAM+16*32,a1
    move.w  #PLATE_PALS,d0
    bsr     LoadPals
    lea     PlateMap,a0
    moveq   #TITLE_STRIPS,d0
    moveq   #SPR_ARENA,d1
    moveq   #8,d2
    bra     LoadPicture
| a1 = lines of column, row, palette, text; -1 ends them
PrintTab:
1:  move.w  (a1)+,d0
    bmi   2f
    move.w  (a1)+,d1
    move.w  (a1)+,d2
    movea.l (a1)+,a0
    bsr     Print
    bra   1b
2:  rts

AttractInit:
    clr.b   HowPg
AttractShow:
    bsr   PlateShow
    move.b  #4,State
    tst.b   HowPg
    bne   803f
    lea     HowTab,a1
    bra   PrintTab
| What to pick up (Leon, 7 Dec 2026: "could not see how to top up the sanity and soul
| again"): the four relics that fill a meter, drawn as they lie in play, each with its
| name and what it gives (p.4's figures), and D's trade. The page and its words are mine.
803: lea    GamePal+(PAL_PICK-48)*32,a0 | their four palettes, where the select screen keeps its own
    lea     PALRAM+PAL_SEL*32,a1
    moveq   #4,d0
    bsr     LoadPals
    lea     RelTab,a1
    bsr     PrintTab
    lea     RelIcons(pc),a2
    moveq   #SPR_SEL,d6
    moveq   #3,d7
804: move.w d6,d0
    move.w  (a2)+,d1
    move.w  (a2)+,d2
    bsr     Tiles2
    move.w  d6,d0
    addi.w  #SCB2,d0
    move.w  d0,(a5)
    move.w  #0x0FFF,2(a5)
    move.w  #0x0FFF,2(a5)
    move.w  d6,d0
    addi.w  #SCB3,d0
    move.w  d0,(a5)
    move.w  (a2)+,2(a5)
    move.w  #0x0040,2(a5)
    move.w  d6,d0
    addi.w  #SCB4,d0
    move.w  d0,(a5)
    move.w  #24<<7,2(a5)
    addq.w  #2,d6
    dbra    d7,804b
    rts
RelIcons:                               | tile, attribute, SCB3 (y 40, 72, 104, 136; two tiles tall)
    .word   T_PICK+12, (PAL_SEL+3)<<8, ((496-40)<<7)+2      | blood chalice
    .word   T_PICK+4, (PAL_SEL+1)<<8, ((496-72)<<7)+2       | clarity flask
    .word   T_PICK+8, (PAL_SEL+2)<<8, ((496-104)<<7)+2      | soul fragment
    .word   T_PICK+0, (PAL_SEL+0)<<8, ((496-136)<<7)+2      | Elder Sign
AttractRun:
    cmpi.w  #30,StateT
    bcs   1f
    btst    #4,PadEdge
    bne   2f
    btst    #0,SysEdge
    bne   2f
    btst    #5,PadEdge                  | B: back to the title
    bne     TitleShow
    btst    #6,PadEdge                  | C: the other page
    bne   3f
    cmpi.w  #720,StateT
    bcs   1f
    tst.b   HowPg                       | left alone: the controls, what to pick up, the rankings
    bne     RankInit
3:  bchg    #0,HowPg
    bra     AttractShow
1:  rts
2:  bra     SelectInit

| CHARACTER SELECT (p.7 state list). Both investigators stand on the plate at
| three times their size in play. Left and right choose; the chosen one walks,
| the other stands dimmed. A or start, or twenty seconds, begins the run: the
| chosen one raises the revolver and fires, and the game starts three quarters
| of a second later. The two play alike (p.2: "No permanent combat power
| advantages"). The layout and the timings are mine.
    .equ SPR_SEL, 100                   | two figures, four strips of six tiles each
SelectInit:
    bsr     PlateShow
    move.b  #6,State
    lea     SelPal,a0
    lea     PALRAM+PAL_SEL*32,a1
    moveq   #4,d0
    bsr     LoadPals
    clr.b   SelGo
    clr.b   SelD0
    clr.b   SelD1
    lea     SelTab,a1
    bsr     PrintTab
    bsr     SelNames
    bsr     SelOpts
    clr.b   SeedHold
    move.w  #SCB3+SPR_SEL,(a5)          | both stand with their heads at y = 64
    move.w  #((496-64)<<7)+6,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #((496-64)<<7)+6,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #SCB4+SPR_SEL,(a5)
    move.w  #(100-32)<<7,2(a5)
    move.w  #SCB4+SPR_SEL+4,(a5)
    move.w  #(228-32)<<7,2(a5)
    bsr     SelDraw
    moveq   #0x24,d0
    bra     SndPut

SelectRun:
    tst.b   SelGo
    beq   1f
    addq.b  #1,SelGo
    cmpi.b  #45,SelGo
    bcc     PlayInit
    bra     SelDraw
1:  move.b  Hero,d1
    btst    #2,PadEdge
    beq   2f
    clr.b   Hero
2:  btst    #3,PadEdge
    beq   3f
    move.b  #1,Hero
3:  cmp.b   Hero,d1
    beq   4f
    bsr     SelNames
    moveq   #0x25,d0
    bsr     SndPut
4:  btst    #6,PadEdge                  | C: flashes and shake full or reduced (p.3)
    beq   41f
    bchg    #0,Opt
    bsr     SelOpts
    moveq   #0x25,d0
    bsr     SndPut
41: move.b  Pad,d0                      | up and down: the seed (p.6: "seeds entered manually").
    andi.w  #3,d0                       | A press is one; held, it runs, and after a second and
    beq   46f                           | a half by tens. Below 1 is RANDOM.
    cmpi.b  #3,d0
    beq   46f
    moveq   #1,d1
    addq.b  #1,SeedHold
    bcc   42f
    move.b  #200,SeedHold
42: cmpi.b  #1,SeedHold
    beq   43f
    cmpi.b  #20,SeedHold
    bcs   47f
    move.b  SeedHold,d2
    andi.b  #3,d2
    bne   47f
    cmpi.b  #90,SeedHold
    bcs   43f
    moveq   #10,d1
43: btst    #0,d0
    bne   44f
    neg.w   d1
44: add.w   Seed,d1
    bpl   45f
    move.w  #9999,d1
45: cmpi.w  #9999,d1
    bls   451f
    moveq   #0,d1
451: move.w d1,Seed
    bsr     SelOpts
    bra   47f
46: clr.b   SeedHold
47: cmpi.w  #20,StateT
    bcs     SelDraw
    btst    #4,PadEdge
    bne   5f
    btst    #0,SysEdge
    bne   5f
    cmpi.w  #1200,StateT
    bcs     SelDraw
5:  move.b  #1,SelGo
    bsr     SavePut                     | who, which seed and the flashes are kept
    moveq   #0x21,d0
    bsr     SndPut
| the two figures: tiles are written only when a figure's picture changes
SelDraw:
    moveq   #0,d6
1:  moveq   #0,d4                       | d4 = picture: the walk, or aim then fire once chosen
    move.w  #PAL_SEL+2,d2               | d2 = palette: dimmed unless chosen
    cmp.b   Hero,d6
    bne   3f
    move.w  #PAL_SEL,d2
    move.b  SelGo,d4
    beq   2f
    cmpi.b  #8,d4
    scc     d4
    andi.w  #1,d4
    addq.w  #6,d4
    bra   3f
2:  move.w  StateT,d4
    lsr.w   #3,d4
    divu    #6,d4
    swap    d4
    ext.l   d4
3:  add.w   d6,d2
    move.w  d4,d0
    addq.w  #1,d0
    cmp.b   Hero,d6
    beq   4f
    ori.b   #0x80,d0
4:  lea     SelD0,a0
    cmp.b   (a0,d6.w),d0
    beq   6f
    move.b  d0,(a0,d6.w)
    lsl.w   #8,d2
    mulu    #24,d4
    addi.w  #T_BIGDET,d4
    tst.w   d6
    beq   41f
    addi.w  #T_BIGARC-T_BIGDET,d4
41: move.w  d4,d1
    move.w  d6,d3
    lsl.w   #2,d3
    addi.w  #SPR_SEL,d3
    moveq   #5,d5
    moveq   #3,d7
5:  move.w  d3,d0
    bsr     Strip
    addq.w  #6,d1
    addq.w  #1,d3
    dbra    d7,5b
6:  addq.w  #1,d6
    cmpi.w  #2,d6
    bne   1b
    rts
| the seed and the flashes setting
SelOpts:
    tst.w   Seed
    bne   1f
    lea     TxtSel5,a0                  | its spaces wipe the longer line
    moveq   #18,d0
    moveq   #22,d1
    move.w  #0x1000,d2
    bsr     Print
    bra   2f
1:  lea     TxtSel9,a0
    moveq   #18,d0
    moveq   #22,d1
    move.w  #0x1000,d2
    bsr     Print
    moveq   #0,d3
    move.w  Seed,d3
    moveq   #4,d4
    moveq   #32,d0
    moveq   #22,d1
    move.w  #0x1000,d2
    bsr     PrintDec
2:  lea     TxtSel7,a0
    btst    #0,Opt
    beq   3f
    lea     TxtSel8,a0
3:  moveq   #32,d0
    moveq   #24,d1
    move.w  #0x1000,d2
    bra     Print
| the names under them: the chosen one's in amber, the other's in grey
SelNames:
    lea     TxtSel1,a0
    moveq   #6,d0
    moveq   #20,d1
    move.w  #0x1000,d2
    tst.b   Hero
    beq   1f
    move.w  #0x6000,d2
1:  bsr     Print
    lea     TxtSel2,a0
    moveq   #22,d0
    moveq   #20,d1
    move.w  #0x6000,d2
    tst.b   Hero
    beq   2f
    move.w  #0x1000,d2
2:  bra     Print

| RESULTS (p.7 state list; p.2: "records the time, score, final sanity, vitality,
| soul"). After the defeat words or the Dreamer; a button after a second, or
| twenty seconds, goes back to the title.
ResultsInit:
    bsr   PlateShow
    move.b  #5,State
    move.l  Score,d0
    cmp.l   Best,d0
    bls   0f
    move.l  d0,Best
0:  bsr     RankAdd
    lea     TxtRes0,a0
    moveq   #4,d0
    move.w  #0x1000,d2
    tst.b   Won
    bne   2f
    lea     TxtRes1,a0
    moveq   #9,d0
    move.w  #0x3000,d2
2:  moveq   #5,d1
    bsr     Print
    lea     ResTab,a1
    bsr   PrintTab
    moveq   #27,d0
    moveq   #8,d1
    bsr     PrintClock
    move.l  Score,d6
    moveq   #10,d7
    bsr   Print8
    move.l  Best,d6
    moveq   #24,d7
    bsr   Print8
    moveq   #0,d3                       | witnessed: how many of the twelve this run met (p.12:
    move.w  RunMet,d0                   | "witnessed entities")
    moveq   #11,d1
1:  btst    d1,d0
    beq   2f
    addq.w  #1,d3
2:  dbra    d1,1b
    moveq   #2,d4
    moveq   #25,d0
    moveq   #22,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    moveq   #0,d3
    move.w  Kills,d3
    moveq   #4,d4
    moveq   #28,d0
    moveq   #12,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    moveq   #0,d3
    move.w  Relics,d3
    moveq   #4,d4
    moveq   #28,d0
    moveq   #14,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    moveq   #0,d3
    move.b  San,d3
    moveq   #3,d4
    moveq   #29,d0
    moveq   #16,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    moveq   #0,d3
    move.b  Vit,d3
    moveq   #3,d4
    moveq   #29,d0
    moveq   #18,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    moveq   #0,d3
    move.b  Soul,d3
    moveq   #3,d4
    moveq   #29,d0
    moveq   #20,d1
    move.w  #0x1000,d2
    bra     PrintDec
| d6 = a score, d7 = row: eight digits ending at column 31
Print8:
    cmpi.l  #99999999,d6
    bls   1f
    move.l  #99999999,d6
1:  divu    #10000,d6                   | high four digits, low four in the remainder
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #24,d0
    move.w  d7,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    swap    d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #28,d0
    move.w  d7,d1
    move.w  #0x1000,d2
    bra     PrintDec
ResultsRun:
    cmpi.w  #60,StateT
    bcs   2f
    move.b  PadEdge,d0
    andi.b  #0xF0,d0
    bne   1f
    btst    #0,SysEdge
    bne   1f
    cmpi.w  #1200,StateT
    bcs   2f
1:  tst.b   RankNew                     | it took a place: the table next
    bne     RankInit
    bra     TitleInit
2:  rts

| ------------------------------------------------------------------ defeat and witness
DefeatInit:
    move.b  #2,State
    clr.b   Won
    clr.w   StateT
    moveq   #0x12,d0
    bsr     SndPut
    moveq   #0x2B,d0
    bsr     SndPut
    lea     TxtDefeat,a0
    moveq   #9,d0
    moveq   #13,d1
    move.w  #0x3000,d2
    bsr     Print
    bsr     DefeatWhy
    bra   ResultText

| Which meter ended it (Leon, 7 Dec 2026: he took a fall for want of soul and could not
| tell). Only vitality or sanity at nothing ends a run (p.4); the words are mine.
DefeatWhy:
    lea     TxtWhyVit,a0
    moveq   #9,d0
    tst.w   Vit
    beq   784f
    lea     TxtWhySan,a0
    moveq   #10,d0
784: moveq  #11,d1
    move.w  #0x0000,d2
    bra     Print

| The 20:00 scene (p.11), from Leon's three layers. Times are frames from here,
| which is 1.5 s after the clock stopped: the sea fades up (to 24), the camera
| lifts and the parted sea comes up in front (to 150, the design's 4.0 s), the
| Dreamer rises from behind the horizon growing from half size to full (to 330,
| 7.0 s), his eyes light at 300, he is held with lightning (to 510, 10.0 s),
| then the words and the tally. A button counts from 630, the design's 12 s.
GalleryInit:                            | from the bestiary (the pitch: "the final scene is
    st      Gallery                     | unlocked in the gallery"): the scene alone, no tally,
    st      SeenWas                     | and the title after it
    moveq   #0x13,d0
    bsr     SndPut
    bra   WitnessShow
WitnessInit:
    moveq   #7,d0
    bsr     Meet
    st      Won
    addi.l  #50000,Score                | victory bonus (p.6)
    clr.b   Gallery
    move.b  Seen,SeenWas
    move.b  #1,Seen
    bsr     SavePut
WitnessShow:
    move.b  #3,State
    clr.w   StateT
    clr.b   ShadowOn
    bsr     HideSprites
    bsr     FixClear
    lea     EndPal,a0
    lea     PALRAM+16*32,a1
    move.w  #END_PALS,d0
    bsr     LoadPals
    lea     EndSeaDim1,a0
    bsr     SeaPals
    move.w  #EYE_DIM,d0
    bsr     EyeSet
    lea     EndSkyMap,a0
    moveq   #SPR_SKY,d1
    moveq   #15,d3
    moveq   #-16,d4
    bsr     LoadLayer
    lea     EndDreamMap,a0
    moveq   #SPR_DREAM,d1
    moveq   #14,d3
    move.w  #224,d4
    bsr     LoadLayer
    lea     EndSeaMap,a0
    moveq   #SPR_SEA,d1
    moveq   #END_SEA_ROWS,d3
    move.w  #END_SEA_TOP-16,d4
    bsr     LoadLayer
    lea     EndFrontMap,a0
    moveq   #SPR_FRONT,d1
    moveq   #14,d3
    move.w  #224,d4
    bsr     LoadLayer
    lea     DTentPal,a0                 | his tentacles (v3/sheet-tentacles.png): two palettes,
    lea     PALRAM+PAL_DTENT*32,a1      | full size, out of sight under the near sea until he rises
    moveq   #2,d0
    bsr     LoadPals
    move.w  #1,4(a5)
    move.w  #SCB2+SPR_DTENT,(a5)
    moveq   #11,d0
1:  move.w  #0x0FFF,2(a5)
    dbra    d0,1b
    bsr     TentPut
    lea     WitPal,a0                   | the witness: whoever was played, seen from behind at
    move.w  #T_WIT,d1                   | the foot of the stair, three strips of three tiles
    tst.b   Hero                        | in front of the parted sea
    beq   1f
    lea     32(a0),a0
    addi.w  #9,d1
1:  lea     PALRAM+PAL_WIT*32,a1
    moveq   #1,d0
    bsr     LoadPals
    moveq   #SPR_WIT,d0
    move.w  #PAL_WIT<<8,d2
    moveq   #SPR_WIT+2,d3
    bsr     Tiles3
    move.w  #SCB2+SPR_WIT,(a5)
    move.w  #0x0FFF,2(a5)
    move.w  #0x0FFF,2(a5)
    move.w  #0x0FFF,2(a5)
    move.w  #SCB4+SPR_WIT,(a5)
    move.w  #WIT_X<<7,2(a5)
    move.w  #224,d4
    bsr     WitY
    moveq   #0x29,d0                    | the low pulse (p.11: "a sub-bass pulse")
    bra     SndPut

| d4 = y of the parted sea's top: the witness stands on it. Keeps d4.
WitY:
    move.w  #1,4(a5)
    move.w  #SCB3+SPR_WIT,(a5)
    move.w  #496-WIT_Y,d0
    sub.w   d4,d0
    andi.w  #0x1FF,d0
    lsl.w   #7,d0
    addq.w  #3,d0
    move.w  d0,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #0x0040,2(a5)
    rts

| a0 = the sea layers' palettes at one brightness
SeaPals:
    lea     PALRAM+16*32,a1
    move.w  #END_SEA_PALS,d0
    bra     LoadPals

| d0 = the colour of his eyes
EyeSet:
    lea     EyeTab,a0
    lea     PALRAM,a1
1:  move.w  (a0)+,d1
    beq   2f
    move.w  d0,(a1,d1.w)
    bra   1b
2:  rts

| A layer of 19 strips. a0 = map (tile, attribute pairs, strip by strip), d1 = first
| sprite, d3 = tiles a strip, d4 = y of its top. Full size, at x 8.
LoadLayer:
    movem.l d5-d7,-(sp)
    move.w  #1,4(a5)
    moveq   #TITLE_STRIPS-1,d7
    move.w  d1,d6
1:  move.w  d6,d5
    lsl.w   #6,d5
    move.w  d5,(a5)
    move.w  d3,d5
    add.w   d5,d5
    subq.w  #1,d5
2:  move.w  (a0)+,2(a5)
    dbra    d5,2b
    moveq   #32,d5                      | the rest of the strip's 32 tiles empty
    sub.w   d3,d5
    add.w   d5,d5
    subq.w  #1,d5
3:  move.w  #0,2(a5)
    dbra    d5,3b
    addq.w  #1,d6
    dbra    d7,1b
    move.b  d0,REG_DIPSW
    move.w  d1,d5
    addi.w  #SCB2,d5
    move.w  d5,(a5)
    moveq   #TITLE_STRIPS-1,d7
4:  move.w  #0x0FFF,2(a5)
    dbra    d7,4b
    bsr   LayerY
    move.w  d1,d5
    addi.w  #SCB3+1,d5
    move.w  d5,(a5)
    moveq   #TITLE_STRIPS-2,d7
5:  move.w  #0x0040,2(a5)               | the rest stick to the first
    dbra    d7,5b
    move.w  d1,d5
    addi.w  #SCB4,d5
    move.w  d5,(a5)
    move.w  #8<<7,2(a5)
    movem.l (sp)+,d5-d7
    rts
| d1 = a layer's first sprite, d3 = its tiles a strip, d4 = y of its top
LayerY:
    move.w  d1,d0
    addi.w  #SCB3,d0
    move.w  d0,(a5)
    move.w  #496,d0
    sub.w   d4,d0
    andi.w  #0x1FF,d0
    lsl.w   #7,d0
    or.w    d3,d0
    move.w  d0,2(a5)
    rts

| The Dreamer at any size: d5 = his width in pixels (152 to 304), d6 = y of his
| top. The width is shared out among the 19 strips, 8 to 16 px each, and the
| height follows it; he stays centred.
DreamPut:
    movem.l d2-d4/d7,-(sp)
    move.w  #1,4(a5)
    moveq   #0,d0
    move.w  d5,d0
    lsl.l   #8,d0
    divu    #304,d0
    subq.w  #1,d0
    andi.w  #0xFF,d0
    move.w  d0,d3                       | vertical shrink
    moveq   #0,d1
    move.w  d5,d1
    divu    #TITLE_STRIPS,d1
    move.w  d1,d2                       | each strip's width, and
    swap    d1                          | how many get a pixel more
    moveq   #0,d4
    move.w  #SCB2+SPR_DREAM,(a5)
    moveq   #TITLE_STRIPS-1,d7
1:  move.w  d2,d0
    add.w   d1,d4
    cmpi.w  #TITLE_STRIPS,d4
    bcs   2f
    subi.w  #TITLE_STRIPS,d4
    addq.w  #1,d0
2:  subq.w  #1,d0
    lsl.w   #8,d0
    or.w    d3,d0
    move.w  d0,2(a5)
    dbra    d7,1b
    moveq   #SPR_DREAM,d1
    moveq   #14,d3
    move.w  d6,d4
    bsr   LayerY
    move.w  #SCB4+SPR_DREAM,(a5)
    move.w  #160,d0
    move.w  d5,d1
    lsr.w   #1,d1
    sub.w   d1,d0
    lsl.w   #7,d0
    move.w  d0,2(a5)
    movem.l (sp)+,d2-d4/d7
    rts

| His four tentacles (the pitch: "independent animated tentacles"; p.11 lists them as a
| layer). Two drawings of six pictures each, the right-hand pair mirrored. They come up
| from under the near sea as he rises (frames 150 to 330) and sway from then on, each on
| its own clock. Where they stand, how high and how fast are mine. Keeps d7.
    .equ TENT_LOW, 176                  | a tentacle's top while it is out of sight
TentPut:
    movem.l d2-d7/a0-a2,-(sp)
    move.w  StateT,d7
    lea     TentTab(pc),a2
    moveq   #SPR_DTENT,d6
    move.w  #1,4(a5)
1:  move.w  (a2)+,d5                    | x, or the end
    bmi   9f
    move.w  (a2)+,d4                    | its top at rest
    move.w  #TENT_LOW,d3                | y: under the sea, rising with him, at rest
    cmpi.w  #150,d7
    bls   3f
    move.w  d4,d3
    cmpi.w  #330,d7
    bcc   3f
    move.w  #TENT_LOW,d0
    sub.w   d4,d0
    move.w  #330,d1
    sub.w   d7,d1
    mulu    d1,d0
    divu    #180,d0
    add.w   d0,d3
3:  moveq   #0,d0                       | which of the six pictures: its own phase and pace
    move.w  d7,d0
    add.w   (a2)+,d0
    divu    (a2)+,d0
    andi.l  #0xFFFF,d0
    divu    #6,d0
    swap    d0
    move.w  (a2)+,d1                    | bit 0 mirrored, bit 1 the thicker drawing
    btst    #1,d1
    beq   4f
    addq.w  #6,d0
4:  mulu    #36,d0                      | 18 tiles a picture: three strips of six
    lea     DTentMap,a0
    adda.l  d0,a0
    move.w  #PAL_DTENT<<8,d2
    btst    #1,d1
    beq   5f
    move.w  #(PAL_DTENT+1)<<8,d2
5:  moveq   #2,d0                       | strip by strip; mirrored, from the last strip back
6:  move.w  d0,d4
    btst    #0,d1
    bne   7f
    moveq   #2,d4
    sub.w   d0,d4
7:  mulu    #12,d4
    lea     (a0,d4.w),a1
    move.w  d6,d4
    lsl.w   #6,d4
    move.w  d4,(a5)
    move.w  d2,d4
    btst    #0,d1
    beq   8f
    ori.w   #1,d4
8:  move.w  (a1)+,2(a5)
    move.w  d4,2(a5)
    move.w  (a1)+,2(a5)
    move.w  d4,2(a5)
    move.w  (a1)+,2(a5)
    move.w  d4,2(a5)
    move.w  (a1)+,2(a5)
    move.w  d4,2(a5)
    move.w  (a1)+,2(a5)
    move.w  d4,2(a5)
    move.w  (a1)+,2(a5)
    move.w  d4,2(a5)
    addq.w  #1,d6
    dbra    d0,6b
    subq.w  #3,d6                       | y and x on the first strip, the others stick to it
    move.w  d6,d0
    addi.w  #SCB3,d0
    move.w  d0,(a5)
    move.w  #496,d0
    sub.w   d3,d0
    andi.w  #0x1FF,d0
    lsl.w   #7,d0
    addq.w  #6,d0
    move.w  d0,2(a5)
    move.w  #0x0040,2(a5)
    move.w  #0x0040,2(a5)
    move.w  d6,d0
    addi.w  #SCB4,d0
    move.w  d0,(a5)
    lsl.w   #7,d5
    move.w  d5,2(a5)
    addq.w  #3,d6
    bra   1b
9:  movem.l (sp)+,d2-d7/a0-a2
    rts
| x, top at rest, phase, frames a picture, bit 0 mirrored and bit 1 thick
TentTab:
    .word   14, 40, 0, 15, 2            | the thick pair before his wings, over the wave crests
    .word   68, 56, 37, 19, 0           | the slender pair in the dark between wing and head
    .word   204, 50, 11, 17, 1
    .word   258, 46, 60, 14, 3
    .word   -1

| The words go on over the wet stone at the foot of the picture.
WitnessText:
    lea     TxtWitness,a0
    moveq   #2,d0
    moveq   #27,d1
    move.w  #0x1000,d2
    bsr     Print
    lea     TxtScore,a0
    moveq   #4,d0
    moveq   #28,d1
    move.w  #0x0000,d2
    bsr     Print
    move.l  Score,d0
    cmpi.l  #99999999,d0
    bls   1f
    move.l  #99999999,d0
1:  divu    #10000,d0                   | high four digits, low four in the remainder
    move.l  d0,d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #10,d0
    moveq   #28,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    swap    d6
    moveq   #0,d3
    move.w  d6,d3
    moveq   #4,d4
    moveq   #14,d0
    moveq   #28,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    lea     TxtKills,a0
    moveq   #20,d0
    moveq   #28,d1
    move.w  #0x0000,d2
    bsr     Print
    moveq   #0,d3
    move.w  Kills,d3
    moveq   #4,d4
    moveq   #34,d0
    moveq   #28,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    lea     TxtSan,a0
    moveq   #7,d0
    moveq   #29,d1
    move.w  #0x0000,d2
    bsr     Print
    moveq   #0,d3
    move.b  San,d3
    moveq   #3,d4
    moveq   #11,d0
    moveq   #29,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    lea     TxtVit,a0
    moveq   #17,d0
    moveq   #29,d1
    move.w  #0x0000,d2
    bsr     Print
    moveq   #0,d3
    move.b  Vit,d3
    moveq   #3,d4
    moveq   #21,d0
    moveq   #29,d1
    move.w  #0x1000,d2
    bsr     PrintDec
    lea     TxtSol,a0
    moveq   #27,d0
    moveq   #29,d1
    move.w  #0x0000,d2
    bsr     Print
    moveq   #0,d3
    move.b  Soul,d3
    moveq   #3,d4
    moveq   #31,d0
    moveq   #29,d1
    move.w  #0x1000,d2
    bra     PrintDec

ResultText:
    lea     TxtSurvived,a0
    moveq   #11,d0
    moveq   #15,d1
    move.w  #0x0000,d2
    bsr     Print
    moveq   #24,d0
    moveq   #15,d1
    bsr     PrintClock
    lea     TxtKills,a0
    moveq   #11,d0
    moveq   #17,d1
    move.w  #0x0000,d2
    bsr     Print
    moveq   #0,d3
    move.w  Kills,d3
    moveq   #4,d4
    moveq   #25,d0
    moveq   #17,d1
    move.w  #0x1000,d2
    bra     PrintDec

SeaFade:
    .long   EndSeaDim2, EndSeaDim3, EndPal
FlashAt:                                | lightning: when his eyes light, and three times after
    .word   300, 332, 404, 471, 0
WitnessRun:
    move.w  StateT,d7
    tst.b   SeenWas                     | seen on an earlier run: a button after two seconds
    beq   0f                            | skips it (p.11)
    cmpi.w  #120,d7
    bcs   0f
    move.b  PadEdge,d0
    andi.b  #0xF0,d0
    bne     WitEnd
    btst    #0,SysEdge
    bne     WitEnd
0:  cmpi.w  #24,d7                      | the sea comes up out of the dark
    bhi   1f
    move.w  d7,d0
    andi.w  #7,d0
    bne   1f
    move.w  d7,d0
    lsr.w   #1,d0
    lea     SeaFade-4(pc),a0
    movea.l (a0,d0.w),a0
    bsr     SeaPals
1:  btst    #0,Opt                      | reduced flashes: no lightning
    bne   4f
    lea     FlashAt(pc),a1              | lightning: three frames of the bright set
2:  move.w  (a1)+,d0
    beq   4f
    cmp.w   d0,d7
    bne   3f
    lea     EndSeaFlash,a0
    bsr     SeaPals
    bra   4f
3:  addq.w  #3,d0
    cmp.w   d0,d7
    bne   2b
    lea     EndPal,a0
    bsr     SeaPals
4:  cmpi.w  #24,d7                      | the camera lifts: sky and far sea sink 16 lines, the
    bcs   9f                            | parted sea and the witness come up from below
    bne   41f
    moveq   #0x28,d0
    bsr     SndPut
41:
    cmpi.w  #150,d7
    bhi   5f
    move.w  d7,d5
    subi.w  #24,d5                      | 0..126
    move.w  d5,d4
    mulu    #16,d4
    divu    #126,d4
    subi.w  #16,d4
    move.w  d4,d6
    moveq   #SPR_SKY,d1
    moveq   #15,d3
    bsr     LayerY
    move.w  d6,d4
    addi.w  #END_SEA_TOP,d4
    moveq   #SPR_SEA,d1
    moveq   #END_SEA_ROWS,d3
    bsr     LayerY
    move.w  d5,d4
    mulu    #228,d4
    divu    #126,d4
    neg.w   d4
    addi.w  #224,d4
    moveq   #SPR_FRONT,d1
    moveq   #14,d3
    bsr     LayerY
    bsr     WitY
    bra   9f
5:  cmpi.w  #330,d7                     | he rises: half size to full, his top from the horizon
    bhi   6f                            | to the top of the screen
    move.w  d7,d0
    subi.w  #150,d0                     | 0..180
    move.w  d0,d5
    mulu    #152,d5
    divu    #180,d5
    addi.w  #152,d5
    move.w  d0,d6
    mulu    #162,d6
    divu    #180,d6
    neg.w   d6
    addi.w  #166,d6
    bsr     DreamPut
    bsr     TentPut
    cmpi.w  #150,d7
    bne   51f
    moveq   #0x29,d0
    bsr     SndPut
51: cmpi.w  #300,d7                     | his eyes light: white for six frames
    bne   52f
    move.w  #EYE_WHITE,d0
    bsr     EyeSet
    moveq   #0x27,d0
    bsr     SndPut
52: cmpi.w  #306,d7
    bcs   9f
    bra   7f
6:  cmpi.w  #352,d7                     | the roar: he shakes for a third of a second
    bhi   7f
    bne   61f
    moveq   #4,d6
    bra   62f
61: moveq   #4,d6
    btst    #0,Opt                      | reduced: no shake
    bne   62f
    moveq   #3,d6
    btst    #1,d7
    beq   62f
    moveq   #5,d6
62: move.w  #304,d5
    bsr     DreamPut
    cmpi.w  #331,d7
    bne   7f
    moveq   #0x12,d0                    | the music stops and he roars, once (Leon's recording
    bsr     SndPut                      | and its note: "stop/fade music and play roar once")
    moveq   #0x2D,d0
    bsr     SndPut
7:  bsr     TentPut
    move.w  #EYE_LIT,d0                 | and after that they burn, slowly
    btst    #4,d7
    beq   71f
    move.w  #EYE_HOT,d0
71: bsr     EyeSet
    cmpi.w  #510,d7                     | the hold on the gaze: the words and the tally
    bne   8f
    tst.b   Gallery
    beq   72f
    lea     TxtWitness,a0
    moveq   #2,d0
    moveq   #27,d1
    move.w  #0x1000,d2
    bsr     Print
    bra   73f
72: bsr     WitnessText
73: moveq   #0x2C,d0
    bsr     SndPut
8:  cmpi.w  #630,d7
    bcs   9f
    move.b  PadEdge,d0
    andi.b  #0xF0,d0
    bne   81f
    btst    #0,SysEdge
    bne   81f
    cmpi.w  #1800,d7
    bcs   9f
81: bra   WitEnd
9:  rts
WitEnd:
    tst.b   Gallery
    beq     ResultsInit
    clr.b   Gallery
    bra     TitleInit

DefeatRun:
    cmpi.w  #90,StateT                  | a second and a half on the frozen street, then Leon's
    bne   0f                            | picture of what is left (v3/plate-defeat.png), the
    clr.b   ShadowOn                    | same words over its dark middle
    bsr     HideSprites
    bsr     FixClear
    lea     DefeatPal,a0
    lea     PALRAM+16*32,a1
    move.w  #DEFEAT_PALS,d0
    bsr     LoadPals
    lea     DefeatMap,a0
    moveq   #TITLE_STRIPS,d0
    moveq   #SPR_ARENA,d1
    moveq   #8,d2
    bsr     LoadPicture
    lea     TxtDefeat,a0
    moveq   #9,d0
    moveq   #13,d1
    move.w  #0x3000,d2
    bsr     Print
    bsr     DefeatWhy
    bra   ResultText
0:  cmpi.w  #150,StateT                 | and a second of it before a button counts
    bcs   2f
    move.b  PadEdge,d0
    andi.b  #0xF0,d0
    bne   1f
    btst    #0,SysEdge
    bne   1f
    cmpi.w  #900,StateT
    bcs   2f
1:  bra     ResultsInit
2:  rts

TxtVit:     .asciz "VIT"
TxtSan:     .asciz "SAN"
TxtSol:     .asciz "SOL"
TxtScore:   .asciz "SCORE"
TxtTime:    .asciz "TIME"
TxtColon:   .asciz ":"
TxtWeapons: .asciz "WEBLEY  "
            .asciz "TOMMY   "
            .asciz "SHOTGUN "
            .asciz "E-SIGN  "
            .asciz "MI-GO   "
            .asciz "FLAME   "
            .asciz "SYMBIOTE"
TxtRites:   .asciz "RITE PULSE 14"
            .asciz "RITE HAND  18"
            .asciz "RITE EYE   22"
            .asciz "RITE BOOK  35"
TxtDefeat:  .asciz "THE DARKNESS TAKES YOU"
TxtWhyVit:  .asciz "YOUR VITALITY RAN OUT"
TxtWhySan:  .asciz "YOUR SANITY RAN OUT"
TxtStage:   .asciz "STAGE  "
TxtStageNo: .asciz "                     "
TxtStage1:  .asciz "MISKATONIC UNIVERSITY"
TxtStage2:  .asciz "THE ANTARCTIC RUINS"
TxtStage3:  .asciz "THE DREAMLANDS"
TxtStage4:  .asciz "R'LYEH"
TxtWitness: .asciz "YOU HAVE WITNESSED THE GREAT DREAMER"
TxtSurvived: .asciz "SURVIVED"
TxtKills:   .asciz "HORRORS SLAIN"
Msg0:       .byte 0
            .asciz "                           "
Msg1:       .byte 5
            .asciz "ELDER SIGN  THE DRAIN STOPS"
Msg2:       .byte 4
            .asciz "NOT ENOUGH SOUL            "
Msg3:       .byte 2
            .asciz "YOUR MIND SLIPS  D RESTORES"
Msg4:       .byte 1
            .asciz "THOMPSON                   "
Msg5:       .byte 2
            .asciz "CLARITY FLASK  SANITY +20  "
Msg6:       .byte 3
            .asciz "THE TIDE RISES             "
Msg7:       .byte 2
            .asciz "YOUR MIND IS CLEAR         "
    .even
Msg8:       .byte 1
            .asciz "MISKATONIC UNIVERSITY      "
Msg9:       .byte 4
            .asciz "THE MI-GO TEAR AT YOUR MIND"
Msg10:      .byte 2
            .asciz "THE ANTARCTIC RUINS        "
Msg11:      .byte 2
            .asciz "THE DREAMLANDS             "
Msg12:      .byte 4
            .asciz "A STAR-SPAWN WAKES         "
Msg13:      .byte 1
            .asciz "SHOTGUN                    "
Msg14:      .byte 2
            .asciz "R'LYEH RISES               "
Msg15:      .byte 4
            .asciz "THE STARS ALIGN            "
Msg16:      .byte 5
            .asciz "ELDER SIGN PROJECTOR       "
Msg17:      .byte 2
            .asciz "MI-GO RESONATOR            "
Msg18:      .byte 4
            .asciz "BLACK FLAME                "
Msg19:      .byte 4
            .asciz "HAND OF NYARLATHOTEP       "
Msg20:      .byte 1
            .asciz "EYE OF YOG-SOTHOTH         "
Msg21:      .byte 3
            .asciz "THE NECRONOMICON           "
Msg22:      .byte 2
            .asciz "SHOGGOTH SYMBIOTE          "
Msg23:      .byte 5
            .asciz "AMULET OF MNAR             "
Msg24:      .byte 5
            .asciz "THE AMULET TAKES THE BLOW  "
Msg25:      .byte 1
            .asciz "SILVER KEY  NOTHING HARMS  "
Msg26:      .byte 5
            .asciz "DREAMSTONE  THEY SLOW      "
Msg27:      .byte 1
            .asciz "YELLOW MANUSCRIPT          "
Msg28:      .byte 5
            .asciz "BLACK CANDLE  STAY CLOSE   "
Msg29:      .byte 2
            .asciz "HEART OF THE SHOGGOTH      "
Msg30:      .byte 4
            .asciz "FORBIDDEN KNOWLEDGE        "
Msg31:      .byte 1
            .asciz "LAST RITES                 "
Msg32:      .byte 1
            .asciz "THE LAST RITES HOLD YOU    "
Msg33:      .byte 4
            .asciz "A GROWTH SPREADS  SHOOT IT "
Msg34:      .byte 4
            .asciz "HE WEARS YOUR FACE         "
Msg35:      .byte 4
            .asciz "A FALSE RELIC              "
Msg36:      .byte 4
            .asciz "THE ROOM TURNS INSIDE OUT  "
TxtSel0:    .asciz "CHOOSE YOUR INVESTIGATOR"
TxtSel1:    .asciz "THE DETECTIVE"
TxtSel2:    .asciz "THE ARCHIVIST"
TxtSel3:    .asciz "LEFT OR RIGHT    A TO BEGIN"
TxtHow0:    .asciz "THE CONTROLS"
TxtHow1:    .asciz "STICK   MOVE"
TxtHow2:    .asciz "A       FIRE  HOLD TO LOCK AIM"
TxtHow3:    .asciz "B       DASH THROUGH DANGER"
TxtHow4:    .asciz "C       CAST THE FORBIDDEN RITE"
TxtHow5:    .asciz "D       GIVE SOUL FOR SANITY"
TxtHow6:    .asciz "KEEP BODY AND MIND UNTIL 20:00"
TxtHow7:    .asciz "START   PAUSE"
TxtHow8:    .asciz "A BEGIN  B BACK  C PICKUPS"
TxtRel0:    .asciz "WHAT TO PICK UP"
TxtRel1:    .asciz "BLOOD CHALICE"
TxtRel2:    .asciz "+18 VITALITY  COSTS 8 SOUL"
TxtRel3:    .asciz "CLARITY FLASK"
TxtRel4:    .asciz "+20 SANITY"
TxtRel5:    .asciz "SOUL FRAGMENT"
TxtRel6:    .asciz "+9 SOUL"
TxtRel7:    .asciz "ELDER SIGN"
TxtRel8:    .asciz "SANITY STOPS DRAINING  8 S"
TxtRel9:    .asciz "D   12 SOUL BUYS 16 SANITY"
TxtRel10:   .asciz "A BEGIN  B BACK  C CONTROLS"
| Leon's cabinet: A, B and C are the bottom row from the left and D is the top row's left
| button (its RetroArch autoconfig and FinalBurn Neo remap, read 7 Dec 2026). A Neo Geo
| panel has the four in one row, so these two lines belong to this cabinet only.
TxtHow10:   .asciz "PANEL   D  -  -    TOP ROW"
TxtHow11:   .asciz "        A  B  C    BOTTOM ROW"
TxtTit0:    .asciz "B BESTIARY"
TxtTit1:    .asciz "C CONTROLS"
TxtRes0:    .asciz "YOU WITNESSED THE GREAT DREAMER"
TxtRes1:    .asciz "THE DARKNESS TOOK YOU"
TxtRes2:    .asciz "RELICS"
TxtRes3:    .asciz "SANITY"
TxtRes4:    .asciz "VITALITY"
TxtRes5:    .asciz "SOUL"
TxtRes6:    .asciz "BEST SCORE       "
TxtRank0:   .asciz "THE RANKINGS"
TxtRank1:   .asciz "NAME       TIME     SCORE  SEED"
TxtRankNo:  .asciz "---------"
TxtPause:   .asciz "PAUSED"
TxtPause0:  .asciz "      "
TxtSel4:    .asciz "UP DOWN  RUN"
TxtSel5:    .asciz "NEW EVERY TIME    "
TxtSel9:    .asciz "FIXED BY SEED "
TxtSel6:    .asciz "C        FLASHES AND SHAKE"
TxtSel7:    .asciz "FULL"
TxtSel8:    .asciz "LESS"
TxtBest3:   .asciz "C  SEE HIM RISE"
TxtRes7:    .asciz "WITNESSED"
TxtRes8:    .asciz "OF 12"
TxtBest0:   .asciz "THE BESTIARY"
TxtBest1:   .asciz "PAGE    OF 12"
TxtBest2:   .asciz "LEFT OR RIGHT    A TO LEAVE"
Msg38:      .byte 4
            .asciz "A HIDDEN RELIC SHOWS ITSELF"
Msg37:      .byte 4
            .asciz "A VISION OF AZATHOTH       "
Msg39:      .byte 4                     | Leon, 7 Dec 2026: "how do i refill vitailty?"
            .asciz "A BLOOD CHALICE APPEARS    "
Msg40:      .byte 4
            .asciz "BLOOD CHALICE  VITALITY +18"
Msg41:      .byte 4
            .asciz "SOUL FRAGMENT  SOUL +9     "
Msg42:      .byte 4
            .asciz "SOUL IS LOW  PURPLE SHARDS "
Msg43:      .byte 4
            .asciz "THE GROWTH WITHERS         "
| The bestiary's words: nine pages (the ninth for one not yet met) of a name and six
| lines, each 18 characters and a zero, so a page overwrites the last.
BestTxt:
    .asciz "THE DEEP ONE      "
    .asciz "FISH-FOLK OF THE  "
    .asciz "REEF. IT WALKS    "
    .asciz "STRAIGHT AT YOU   "
    .asciz "AND CLAWS FOR 10. "
    .asciz "KEEP YOUR DISTANCE"
    .asciz "AND KEEP FIRING.  "
    .asciz "THE CULTIST       "
    .asciz "ROBED AND HOODED. "
    .asciz "IT STOPS TO CHANT "
    .asciz "AND CASTS A BOLT. "
    .asciz "THE RAISED ARM    "
    .asciz "GLOWS FIRST. STEP "
    .asciz "ASIDE.            "
    .asciz "THE MI-GO         "
    .asciz "FUNGI FROM YUGGOTH"
    .asciz "ON THE WING. WALLS"
    .asciz "DO NOT STOP IT.   "
    .asciz "ITS VIOLET RING   "
    .asciz "WOUNDS THE MIND.  "
    .asciz "LEAVE THE RING.   "
    .asciz "THE SHOGGOTH      "
    .asciz "A SLAVE THING OF  "
    .asciz "THE ICE. IT CREEPS"
    .asciz "CLOSE AND LASHES. "
    .asciz "KILLED, IT SPLITS "
    .asciz "IN TWO. FINISH    "
    .asciz "BOTH HALVES.      "
    .asciz "THE HUNTING HORROR"
    .asciz "A WINGED SERPENT. "
    .asciz "IT COILS IN THE   "
    .asciz "AIR AND THEN      "
    .asciz "CHARGES IN A LINE."
    .asciz "MOVE WHEN IT      "
    .asciz "COILS.            "
    .asciz "THE STAR-SPAWN    "
    .asciz "A LESSER KIN OF   "
    .asciz "THE DREAMER. IT   "
    .asciz "SLAMS AND ROARS   "
    .asciz "AND RAISES ARMS   "
    .asciz "FROM THE GROUND.  "
    .asciz "ONE AT A TIME.    "
    .asciz "THE CRAWLING CHAOS"
    .asciz "NYARLATHOTEP WEARS"
    .asciz "NO FACE BUT YOURS."
    .asciz "ITS COPIES COST   "
    .asciz "SANITY TO TOUCH.  "
    .asciz "ANY HIT UNDOES    "
    .asciz "THEM.             "
    .asciz "GREAT CTHULHU     "
    .asciz "HE CANNOT BE      "
    .asciz "FOUGHT. LAST UNTIL"
    .asciz "THE STARS ARE     "
    .asciz "RIGHT AND MEET    "
    .asciz "HIS GAZE.         "
    .asciz "                  "
    .asciz "NOT YET MET       "
    .asciz "A SHAPE IN THE    "
    .asciz "DARK. MEET IT IN  "
    .asciz "A RUN AND ITS     "
    .asciz "PAGE WILL FILL.   "
    .asciz "                  "
    .asciz "                  "
    .asciz "FATHER DAGON      "
    .asciz "HE IS THE TIDE AT "
    .asciz "INNSMOUTH. THE SEA"
    .asciz "CROSSES THE WALLS,"
    .asciz "SLOWS YOU AND     "
    .asciz "DRAINS SANITY.    "
    .asciz "STAND CLEAR OF IT."
    .asciz "YOG-SOTHOTH       "
    .asciz "THE GATE AND THE  "
    .asciz "KEY. ITS GATES IN "
    .asciz "THE DREAMLANDS    "
    .asciz "CARRY YOU ACROSS  "
    .asciz "THE COURT IN ONE  "
    .asciz "STEP.             "
    .asciz "SHUB-NIGGURATH    "
    .asciz "THE GROWTH IN THE "
    .asciz "ICE IS HERS. IT   "
    .asciz "SPREADS, WOUNDS AT"
    .asciz "A TOUCH AND BREEDS"
    .asciz "YOUNG. SHOOT IT   "
    .asciz "AND IT WITHERS.   "
    .asciz "AZATHOTH          "
    .asciz "THE BLIND CENTRE  "
    .asciz "OF ALL. TAKE A    "
    .asciz "GATE WITH SANITY  "
    .asciz "UNDER 25 TO SEE   "
    .asciz "ITS COURT. THE    "
    .asciz "SIGHT COSTS 5.    "
    .even
    .even
| the controls page: column, row, palette << 12, text
HowTab:
    .word   14, 5, 0x1000
    .long   TxtHow0
    .word   5, 7, 0x0000
    .long   TxtHow1
    .word   5, 9, 0x0000
    .long   TxtHow2
    .word   5, 11, 0x0000
    .long   TxtHow3
    .word   5, 13, 0x0000
    .long   TxtHow4
    .word   5, 15, 0x0000
    .long   TxtHow5
    .word   5, 17, 0x0000
    .long   TxtHow7
    .word   5, 19, 0x0000
    .long   TxtHow10
    .word   5, 21, 0x0000
    .long   TxtHow11
    .word   5, 23, 0x0000
    .long   TxtHow6
    .word   7, 25, 0x1000
    .long   TxtHow8
    .word   -1
RelTab:
    .word   12, 5, 0x1000
    .long   TxtRel0
    .word   9, 7, 0x3000
    .long   TxtRel1
    .word   9, 9, 0x0000
    .long   TxtRel2
    .word   9, 11, 0x2000
    .long   TxtRel3
    .word   9, 13, 0x0000
    .long   TxtRel4
    .word   9, 15, 0x4000
    .long   TxtRel5
    .word   9, 17, 0x0000
    .long   TxtRel6
    .word   9, 19, 0x5000
    .long   TxtRel7
    .word   9, 21, 0x0000
    .long   TxtRel8
    .word   5, 23, 0x0000
    .long   TxtRel9
    .word   6, 25, 0x1000
    .long   TxtRel10
    .word   -1
| the title: what B and C do, either side of the figure on the quay
TitleTab:
    .word   6, 26, 0x1000
    .long   TxtTit0
    .word   23, 26, 0x1000
    .long   TxtTit1
    .word   -1
RankTab:
    .word   14, 5, 0x1000
    .long   TxtRank0
    .word   6, 7, 0x6000
    .long   TxtRank1
    .word   -1
BestTab:
    .word   14, 5, 0x1000
    .long   TxtBest0
    .word   18, 22, 0x0000
    .long   TxtBest1
    .word   7, 24, 0x0000
    .long   TxtBest2
    .word   -1
SelTab:
    .word   8, 5, 0x1000
    .long   TxtSel0
    .word   7, 26, 0x0000
    .long   TxtSel3
    .word   4, 22, 0x0000
    .long   TxtSel4
    .word   4, 24, 0x0000
    .long   TxtSel6
    .word   -1
ResTab:
    .word   8, 8, 0x0000
    .long   TxtTime
    .word   8, 10, 0x0000
    .long   TxtScore
    .word   8, 12, 0x0000
    .long   TxtKills
    .word   8, 14, 0x0000
    .long   TxtRes2
    .word   8, 16, 0x0000
    .long   TxtRes3
    .word   8, 18, 0x0000
    .long   TxtRes4
    .word   8, 20, 0x0000
    .long   TxtRes5
    .word   8, 22, 0x0000
    .long   TxtRes7
    .word   28, 22, 0x1000
    .long   TxtRes8
    .word   6, 24, 0x0000
    .long   TxtRes6
    .word   -1
MsgTab:
    .long   Msg0, Msg1, Msg2, Msg3, Msg4, Msg5, Msg6, Msg7, Msg8, Msg9, Msg10, Msg11, Msg12, Msg13, Msg14, Msg15
    .long   Msg16, Msg17, Msg18, Msg19, Msg20, Msg21, Msg22, Msg23, Msg24, Msg25, Msg26, Msg27, Msg28, Msg29
    .long   Msg30, Msg31, Msg32, Msg33, Msg34, Msg35, Msg36, Msg37, Msg38, Msg39, Msg40, Msg41, Msg42, Msg43

    .include "play.s"
    .include "draw.s"
    .include "assets.s"
