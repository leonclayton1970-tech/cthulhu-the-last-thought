| play.s. The simulation, stepped 60 times a second whatever the video rate.
| Numbers are the design's initial tuning (low-level design v2, pages 3 to 7)
| turned into steps: speeds are 1/256 pixel a step, meters are 8.8 fixed.

    .equ SPD_WALK,  461                 | 108 px/s (p.3)
    .equ SPD_DASH,  1067                | 250 px/s for 0.15 s
    .equ SPD_DEEP,  188                 | 44 px/s (p.5)
    .equ SPD_CULT,  128                 | 30 px/s
    .equ SPD_MIGO,  282                 | 66 px/s
    .equ SPD_SHOG,  107                 | 25 px/s
    .equ SPD_BLOB,  171                 | 40 px/s
    .equ SPD_HORROR, 363                | 85 px/s
    .equ SPD_CHARGE, 900                | its charge, 211 px/s (mine; 258 before 9 Dec 2026)
    .equ SPD_SPAWN, 141                 | 33 px/s
    .equ SPD_COPY,  256                 | a copy, 60 px/s (mine)
    .equ SPD_ESHOT, 384                 | 90 px/s: my figure, the design gives none
    .equ MAXRES,    25600
    | Leon, 7 Dec 2026, after his first goes (longest 2:06): "it get very hard too fast. like
    | i cant get off the first screen". The figures below are mine and depart from the design's
    | "initial tuning" (p.3: 0.65 s untouchable after a body hit; p.6: 6-12 then 12-24 alive in
    | the first chapter; the chalice rule was already mine). See BUILD_NOTES "The opening eased".
    .equ HIT_GRACE, 51                   | steps untouchable after any hit, on top of the design's
    .equ CEIL3, 2                       | the third chapter's share of the table, in eighths
    .equ GROW_HP, 900                   | a growth takes a Shoggoth's worth of shooting to wither
    .equ GROW_BROOD, 4                  | a growth breeds no blob while this many are about
    | 9 Dec 2026, the late chapters (BUILD_NOTES "The late chapters eased"): every bot fell
    | inside two minutes of entering chapters three to five. Figures mine; the earlier ones in brackets.
    .equ SHOG_MAX, 1                    | Shoggoths at once (2)
    .equ CEIL4, 2                       | the fourth chapter's share of the table, in eighths (3)
    .equ CEIL5, 2                       | the fifth's (3)
    .equ HORR_MAX, 3                    | Hunting Horrors at once (6, mine)
    .equ HORR_DMG, 8                    | vitality a Horror's charge takes (12, mine)
    .equ LASH_DMG, 7                    | vitality a Shoggoth's lash takes (10, mine)
    .equ HORR_REST, 90                  | steps a Horror hangs spent after a charge (40, mine)
    .equ TENT_DMG, 12                   | vitality a tentacle takes, Star-spawn line and R'lyeh lane (p.5: 18 VIT)
    .equ CHAL_UNDER, MAXRES*6/10           | a blood chalice is offered when vitality is under this,
    .equ CHAL_EVERY, 1                  | at every so many resource checks (15 s apart)
    .equ SOUL_PITY, 40*256              | soul under this at a resource check: a second fragment (p.4: "low-resource pity drops")

    .macro dec8 var
    tst.b   \var
    beq   9f
    subq.b  #1,\var
9:
    .endm

| ------------------------------------------------------------------ new run
PlayInit:
    moveq   #0,d6
    move.w  StateT,d6                   | how long the select screen waited: varies the seeds
    tst.w   Seed                        | unless a seed was entered: then the same run every time
    beq   0f
    move.w  Seed,d6
    mulu    #40503,d6
0:
    move.b  #1,State
    clr.w   StateT
    clr.b   ShadowOn
    bsr     HideSprites
    bsr     FixClear
    moveq   #0x1B,d0                    | Leon's chapter music (7 Dec 2026): the first chapter's,
    bsr     SndPut                      | in the normal take
    moveq   #0x15,d0
    bsr     SndPut
    lea     GameStart,a0
    move.w  #(GameEnd-GameStart)/2-1,d0
1:  clr.w   (a0)+
    dbra    d0,1b
    move.l  #0x1F2E3D4C,d0
    add.l   d6,d0
    move.l  d0,RngDir
    move.l  #0x9E3779B9,d0
    add.l   d6,d0
    move.l  d0,RngDrop
    move.l  #0x2545F491,RngFx
    move.w  Seed,RunSeed
    move.w  #MAXRES,Vit
    move.w  #MAXRES,San
    move.w  #MAXRES,Soul
    move.w  #20,Mult
    move.l  #160<<8,PlayerX
    move.l  #150<<8,PlayerY
    move.b  #4,Facing
    move.b  #1,WLevel
    move.w  #1024,Credit
    move.l  #ArenaSolid,SolidPtr
    clr.b   PalMode
    clr.b   PalReq
    clr.b   FadeDark
    clr.b   FadeReq
    clr.w   ChapT
    clr.b   SoulLow

    lea     ArenaPal0,a0
    lea     PALRAM+PAL_ARENA*32,a1
    moveq   #32,d0
    bsr     LoadPals
    lea     GamePal,a0
    lea     PALRAM+48*32,a1
    moveq   #GAME_PALS,d0
    bsr     LoadPals

    move.w  #1,4(a5)
    move.w  #SPR_DYN*64,(a5)            | empty tile maps for every moving sprite
    move.w  #(SPR_END-SPR_DYN)*64-1,d0
1:  move.w  #0,2(a5)
    dbra    d0,1b
    move.w  #SCB2+SPR_DYN,(a5)
    move.w  #SPR_END-SPR_DYN-1,d0
1:  move.w  #0x0FFF,2(a5)
    dbra    d0,1b

    lea     ArenaMap,a0
    moveq   #20,d0
    moveq   #SPR_ARENA,d1
    moveq   #0,d2
    bsr     LoadPicture

    move.w  #SPR_PSHOT,d0               | sprites whose picture never changes
    moveq   #N_PSHOT,d1
    move.w  #T_SHOT,d2
    move.w  #PAL_FX<<8,d3
    bsr     FillTile
    move.w  #SPR_ESHOT,d0
    moveq   #N_ESHOT,d1
    move.w  #T_ESHOT,d2
    move.w  #PAL_BOLT<<8,d3
    bsr     FillTile
    move.w  #SPR_WARD,d0
    move.w  #T_WARD,d1
    move.w  #PAL_WARDP<<8,d2
    bsr     Tiles2
    move.w  #SPR_PULSE*64,d0            | the rings: 8 strips of 8 tiles each
    move.w  #PAL_RING<<8,d4
    bsr     RingTiles
    move.w  #SPR_MRING*64,d0
    move.w  #PAL_MRING<<8,d4
    bsr     RingTiles
    move.w  #(SPR_MRING+8)*64,d0
    bsr     RingTiles

    bsr     HudInit
    move.w  Ticks,LastTicks
    st      ShadowOn
    rts

| d0 = first sprite, d1 = how many, d2 = tile, d3 = attribute: one tile each
FillTile:
    lsl.w   #6,d0
    subq.w  #1,d1
1:  move.w  d0,(a5)
    move.w  d2,2(a5)
    move.w  d3,2(a5)
    addi.w  #64,d0
    dbra    d1,1b
    rts

| d0 = first sprite * 64, d4 = attribute. Keeps d4.
RingTiles:
    move.w  #T_PULSE,d1
    moveq   #7,d2
1:  move.w  d0,(a5)
    moveq   #7,d3
2:  move.w  d1,2(a5)
    move.w  d4,2(a5)
    addq.w  #1,d1
    dbra    d3,2b
    addi.w  #64,d0
    dbra    d2,1b
    rts

| ------------------------------------------------------------------ frame
| One video frame: run the steps that are due, then stage the sprites.
PlayRun:
    btst    #0,SysEdge                  | start pauses (p.3, p.7: "freezes simulation and elapsed
    beq   772f                          | time"). The design keeps this to the home console; it is
    tst.b   EndT                        | on for the arcade board too until Leon says otherwise
    bne   772f
    bchg    #0,Paused
    lea     TxtPause0,a0
    moveq   #0x14,d6
    btst    #0,Paused
    beq   771f
    lea     TxtPause,a0
    moveq   #0x13,d6
771: moveq  #17,d0
    moveq   #14,d1
    move.w  #0x1000,d2
    bsr     Print
    move.w  d6,d0
    bsr     SndPut
772: tst.b  Paused
    beq   773f
    move.w  Ticks,LastTicks             | the tick baseline follows, so nothing is owed on resume
    rts
773: move.w Ticks,d0
    move.w  d0,d1
    sub.w   LastTicks,d1
    move.w  d0,LastTicks
    tst.w   d1
    beq   3f
    cmpi.w  #1,d1
    beq   0f
    addq.w  #1,Dropped                  | the last frame's work ran over
0:
    cmpi.w  #4,d1
    bls   1f
    moveq   #4,d1
1:  subq.w  #1,d1
2:  move.l  CycFrame,d0
    add.l   d0,StepAcc
    dbra    d1,2b
3:  moveq   #0,d7
4:  move.l  StepAcc,d0
    cmpi.l  #400000,d0                  | 24 MHz / 60 (p.7)
    bcs   6f
    subi.l  #400000,d0
    move.l  d0,StepAcc
    cmpi.w  #2,d7
    bcs   5f
    addq.w  #1,Overruns                 | never more than two steps a frame
    bra   4b
5:  move.w  d7,-(sp)
    bsr     Step
    move.w  (sp)+,d7
    addq.w  #1,d7
    clr.b   PadEdge                     | a press is used once
    cmpi.b  #1,State
    beq   4b
    cmpi.b  #2,State                    | the run just ended in defeat: draw him fallen
    beq     Draw
    rts
6:  bra     Draw

Step:
    tst.b   EndT                        | 20:00: nothing moves while he looks up (p.11:
    beq   0f                            | "combat freezes"), then the Dreamer
    subq.b  #1,EndT
    beq     WitnessInit
    rts
0:  tst.w   VisT                        | Azathoth's vision (GateStep): nothing moves and no
    beq   759f                          | time passes while it shows
    subq.w  #1,VisT
    bne   760f
    move.b  Chapter,Arena               | and the Dreamlands come back
    st      ArenaReq
760: rts
759: tst.w  ChapT                       | between two chapters: nothing moves and no time passes
    bne     ChapStep
    addq.l  #1,Tick
    bsr     GridBuild
    bsr     PlayerStep
    bsr     RelicStep
    bsr     RiteStep
    bsr     PShotStep
    bsr     SymStep
    bsr     WaveStep
    bsr     EnemyStep
    bsr     EShotStep
    bsr     MRingStep
    bsr     TentStep
    bsr     GateStep
    bsr     RlyehStep
    bsr     TideStep
    bsr     NyarStep
    bsr     GrowStep
    bsr     PickStep
    bsr     TeleStep
    bsr     PartStep
    bsr     Director
    bra     Rules

| ------------------------------------------------------------------ helpers
| xorshift32 (p.7). a0 = stream -> d0
Rng:
    movem.l d1-d2,-(sp)
    move.l  (a0),d0
    move.l  d0,d1
    moveq   #13,d2
    lsl.l   d2,d1
    eor.l   d1,d0
    move.l  d0,d1
    moveq   #17,d2
    lsr.l   d2,d1
    eor.l   d1,d0
    move.l  d0,d1
    lsl.l   #5,d1
    eor.l   d1,d0
    move.l  d0,(a0)
    movem.l (sp)+,d1-d2
    rts

| a0 = stream, d3 = n -> d0 = 0..n-1
RandN:
    bsr   Rng
    swap    d0
    mulu    d3,d0
    clr.w   d0
    swap    d0
    rts

| d0 = x, d1 = y in pixels -> Z clear when that 8 px cell of the arena is solid.
| Uses d0, d1, a0. (Bit 0 of the map is solid; bit 1 says a solid cell is within one cell.)
SolidAt:
    lsr.w   #3,d0
    lsr.w   #3,d1
    mulu    #40,d1
    add.w   d0,d1
    movea.l SolidPtr,a0
    btst    #0,(a0,d1.w)
    rts

| d0 = x, d1 = y of the feet -> Z set when the investigator's feet fit there
BoxFree:
    movem.l d2-d3,-(sp)
    move.w  d0,d2
    move.w  d1,d3
    subq.w  #5,d0
    bsr   SolidAt
    bne   1f
    move.w  d2,d0
    addq.w  #5,d0
    move.w  d3,d1
    bsr   SolidAt
    bne   1f
    move.w  d2,d0
    subq.w  #5,d0
    move.w  d3,d1
    subq.w  #3,d1
    bsr   SolidAt
    bne   1f
    move.w  d2,d0
    addq.w  #5,d0
    move.w  d3,d1
    subq.w  #3,d1
    bsr   SolidAt
1:  movem.l (sp)+,d2-d3
    rts

| d0,d1 = from, d4,d5 = to (pixels), d2 = speed -> d0,d1 = velocity, d3 = distance
| (distance is the octagon estimate: longer side plus 3/8 of the shorter)
Aim:
    sub.w   d0,d4
    sub.w   d1,d5
    move.w  d4,d0
    bpl   1f
    neg.w   d0
1:  move.w  d5,d1
    bpl   2f
    neg.w   d1
2:  cmp.w   d0,d1
    bls   3f
    exg     d0,d1
3:  move.w  d1,d3
    lsr.w   #2,d3
    lsr.w   #3,d1
    add.w   d1,d3
    add.w   d0,d3
    bne   4f
    moveq   #1,d3
4:  move.w  d4,d0
    muls    d2,d0
    divs    d3,d0
    move.w  d5,d1
    muls    d2,d1
    divs    d3,d1
    rts

| d0 = message, d1 = steps to show it
SetMsg:
    move.b  d0,MsgId
    move.w  d1,MsgT
    rts

| d0 = kind (1 spark, 2 a creature's death splash, 3 a Shoggoth blob going to a
| puddle, 4 a shotgun's blast), d2,d3 = centre in pixels.
| Keeps every register but d0.
AddPart:
    movem.l d1/a0,-(sp)
    lea     Parts,a0
    moveq   #N_PART-1,d1
1:  tst.b   P_TYPE(a0)
    beq   2f
    lea     P_SIZE(a0),a0
    dbra    d1,1b
    bra   3f
2:  move.b  d0,P_TYPE(a0)
    move.w  #10,P_T(a0)                 | a spark: four pictures in ten steps
    cmpi.b  #2,d0                       | a splash or a blob's puddle: 24 steps
    bcs   21f
    move.w  #24,P_T(a0)                 | a splash: six pictures, four steps each
    cmpi.b  #8,d0                       | 8 a false relic found out, 9 a copy undone: six
    bcs   730f                          | pictures, six steps each
    move.w  #36,P_T(a0)
    bra   21f
730: cmpi.b #4,d0
    bne   21f
    move.w  #12,P_T(a0)                 | a shotgun's blast: six pictures, two steps each,
    move.b  Facing,1(a0)                | turned the way he faced
21: move.w  d2,P_X(a0)
    move.w  d3,P_Y(a0)
    clr.w   P_DRAWN(a0)
3:  movem.l (sp)+,d1/a0
    rts

| d0 = damage (8.8), d1 = steps of invulnerability after it
HurtPlayer:
    tst.b   Invuln
    bne   2f
    tst.b   Safe                        | the Silver Key, or a sanctuary
    bne   2f
    addi.b  #HIT_GRACE,d1
    move.b  d1,Invuln
    sub.w   d0,Vit
    bpl   1f
    clr.w   Vit
1:  movem.l d2-d3,-(sp)
    move.l  PlayerX,d2
    asr.l   #8,d2
    move.l  PlayerY,d3
    asr.l   #8,d3
    subi.w  #14,d3
    moveq   #1,d0
    bsr   AddPart
    movem.l (sp)+,d2-d3
    moveq   #0x23,d0
    bsr     SndPut
2:  rts

| Deep One, cultist, Mi-Go, Shoggoth, blob, Hunting Horror, Star-spawn (p.6);
| 50 for a blob is my figure
ScoreTab:
    .word   100, 150, 250, 500, 50, 300, 1000
| a4 = enemy, d0 = damage in tenths. Keeps every register but d0.
HurtEnemy:
    bsr   HurtCore
    moveq   #0x23,d0
    bra     SndPut
| the same without the sound, for the things that strike many at once
HurtCore:
    cmpi.b  #8,E_TYPE(a4)               | a copy is undone by anything at all
    beq     CopyUndo
    move.b  #2,E_FLASH(a4)
    cmpi.b  #4,E_TYPE(a4)
    bne   8f
    cmpi.b  #2,E_STATE(a4)              | a Shoggoth already tearing in two takes no more
    beq   2f
8:  cmpi.b  #7,E_TYPE(a4)
    bne   0f
    cmpi.b  #3,E_STATE(a4)              | nor a Star-spawn already falling
    beq   2f
0:  sub.w   d0,E_HP(a4)
    bgt   2f
    clr.b   E_STUN(a4)
    movem.l d2-d3,-(sp)
    moveq   #0,d2
    move.b  E_TYPE(a4),d2
    add.w   d2,d2
    move.w  ScoreTab-2(pc,d2.w),d0
    mulu    Mult,d0
    divu    #20,d0
    andi.l  #0xFFFF,d0
    add.l   d0,Score
    addq.w  #1,Kills
    tst.w   HeartT                      | the Heart: +1 vitality a kill, 18 at most (p.4)
    beq   713f
    tst.b   HeartN
    beq   713f
    subq.b  #1,HeartN
    addi.w  #256,Vit
    cmpi.w  #MAXRES,Vit
    bls   713f
    move.w  #MAXRES,Vit
713:
    cmpi.b  #7,E_TYPE(a4)
    bne   12f
    move.b  #3,E_STATE(a4)              | the Star-spawn goes down over eight pictures
    move.w  #48,E_T(a4)
    clr.l   E_VX(a4)
    movem.l (sp)+,d2-d3
    bra   2f
12: cmpi.b  #4,E_TYPE(a4)
    bne   1f
    move.b  #2,E_STATE(a4)              | it does not die: it splits (p.5)
    move.w  #24,E_T(a4)
    clr.l   E_VX(a4)
    movem.l (sp)+,d2-d3
    bra   2f
1:  move.l  E_X(a4),d2
    asr.l   #8,d2
    move.l  E_Y(a4),d3
    asr.l   #8,d3
    subi.w  #12,d3
    moveq   #0,d0                       | how it dies: its own six pictures (particles 10 to
    move.b  E_TYPE(a4),d0               | 13, a 32 px cell with its feet where they were), a
    move.b  DieKind-1(pc,d0.w),d0       | blob's puddle, or the plain splash
    cmpi.b  #10,d0
    bcs   11f
    subq.w  #2,d3
11: bsr   AddPart
    clr.b   E_TYPE(a4)
    movem.l (sp)+,d2-d3
2:  rts
DieKind:    .byte   10, 11, 12, 2, 3, 13, 2, 2      | by enemy type, 1 to 8

| d2,d3 = centre (against a body's middle), d4 = reach squared, d5 = damage in
| tenths, d6 = steps the survivors are held still (0 none).
AreaHurt:
    move.w  d5,d0
    bsr   OccDmg
    move.w  d0,d5
    lea     Enemies,a4
    moveq   #N_ENEMY-1,d7
1:  tst.b   E_TYPE(a4)
    beq   2f
    move.l  E_X(a4),d0
    asr.l   #8,d0
    sub.w   d2,d0
    muls    d0,d0
    move.l  E_Y(a4),d1
    asr.l   #8,d1
    subi.w  #12,d1
    sub.w   d3,d1
    muls    d1,d1
    add.l   d1,d0
    cmp.l   d4,d0
    bcc   2f
    move.w  d5,d0
    bsr   HurtCore
    tst.b   d6
    beq   2f
    tst.b   E_TYPE(a4)
    beq   2f
    tst.w   E_HP(a4)
    ble   2f
    move.b  d6,E_STUN(a4)
2:  lea     E_SIZE(a4),a4
    dbra    d7,1b
    rts

| ------------------------------------------------------------------ grid
| Enemies filed by the 16 px cell of their body centre (p.3, p.8).
GridBuild:
    lea     GridHead,a0
    moveq   #69,d0
    moveq   #-1,d1
1:  move.l  d1,(a0)+
    dbra    d0,1b
    lea     GridHead,a0
    lea     GridNext,a2
    lea     Enemies,a1
    moveq   #0,d7
2:  tst.b   E_TYPE(a1)
    beq   3f
    move.l  E_X(a1),d0
    asr.l   #8,d0
    lsr.w   #4,d0
    move.l  E_Y(a1),d1
    asr.l   #8,d1
    subi.w  #12,d1
    lsr.w   #4,d1
    mulu    #20,d1
    add.w   d0,d1
    move.b  (a0,d1.w),(a2,d7.w)
    move.b  d7,(a0,d1.w)
3:  lea     E_SIZE(a1),a1
    addq.w  #1,d7
    cmpi.w  #N_ENEMY,d7
    bne   2b
    rts

| ------------------------------------------------------------------ investigator
DirTab:                                 | by the stick bits R L D U
    .byte   -1, 0, 4, -1, 6, 7, 5, 6, 2, 1, 3, 2, -1, 0, 4, -1
DirX:
    .word   0, 181, 256, 181, 0, -181, -256, -181
DirY:
    .word   -256, -181, 0, 181, 256, 181, 0, -181

PlayerStep:
    dec8    DashCd
    dec8    Invuln
    dec8    RiteCd
    dec8    SwapCd
    dec8    FireFlash
    dec8    PulseT
    dec8    CastT
    tst.w   FireCd
    ble   1f
    subi.w  #256,FireCd
1:
    moveq   #0,d0                       | the Black Flame's pictures: it grows, burns while
    move.b  FlameT,d0                   | A is held (5 to 16 round again), gutters (17 to 24)
    cmpi.b  #5,Weapon
    bne   30f
    btst    #4,Pad
    beq   30f
    tst.b   KneelT
    bne   30f
    addq.b  #1,d0
    cmpi.b  #17,d0
    bcs   32f
    moveq   #5,d0
    bra   32f
30: tst.b   d0
    beq   32f
    cmpi.b  #17,d0
    bcc   31f
    moveq   #16,d0
31: addq.b  #1,d0
    cmpi.b  #25,d0
    bcs   32f
    moveq   #0,d0
32: move.b  d0,FlameT
    tst.b   KneelT                      | on one knee over the book: he does nothing else
    beq   33f
    subq.b  #1,KneelT
    rts
33:
    moveq   #0,d0
    move.b  Pad,d0
    andi.w  #15,d0
    lea     DirTab(pc),a0
    move.b  (a0,d0.w),d0
    move.b  d0,MoveDir
    bmi   2f
    btst    #4,Pad                      | holding A locks the facing (p.3)
    bne   2f
    move.b  d0,Facing
2:
    btst    #5,PadEdge                  | B: dash
    beq   5f
    tst.b   DashCd
    bne   5f
    move.b  MoveDir,d0
    bpl   3f
    move.b  Facing,d0
3:  move.b  d0,DashDir
    move.b  #9,DashT                    | 0.15 s
    move.b  #48,DashCd                  | 0.80 s
    cmpi.b  #7,Invuln                   | 0.12 s untouchable
    bcc   4f
    move.b  #7,Invuln
4:  moveq   #0x25,d0
    bsr     SndPut
    move.l  PlayerX,d2
    asr.l   #8,d2
    move.l  PlayerY,d3
    asr.l   #8,d3
    subq.w  #4,d3
    moveq   #1,d0
    bsr     AddPart
5:
    tst.b   DashT
    beq   6f
    subq.b  #1,DashT
    move.b  DashDir,d0
    move.w  #SPD_DASH,d2
    bra   7f
6:  move.b  MoveDir,d0
    bmi   8f
    move.w  #SPD_WALK,d2
    tst.b   TideIn                      | wading: half speed (mine)
    beq   7f
    lsr.w   #1,d2
7:  ext.w   d0
    add.w   d0,d0
    lea     DirX(pc),a0
    move.w  (a0,d0.w),d3
    muls    d2,d3
    asr.l   #8,d3
    lea     DirY(pc),a0
    move.w  (a0,d0.w),d4
    muls    d2,d4
    asr.l   #8,d4
    bsr     MovePlayer
    addq.w  #1,AnimT
    cmpi.w  #36,AnimT                   | six walk frames, six steps each
    bcs   9f
8:  clr.w   AnimT
9:
    btst    #4,Pad                      | A held: repeat fire
    beq   1f
    tst.w   FireCd
    bgt   1f
    bsr     FireShot
1:
    btst    #6,PadEdge                  | C: the rite he carries (p.3, p.5)
    beq   3f
    tst.b   RiteCd
    bne   3f
    tst.b   RiteT
    bne   3f
    moveq   #0,d0
    move.b  Rite,d0
    add.w   d0,d0
    lea     RiteCost(pc),a0
    move.w  (a0,d0.w),d1
    cmp.w   Soul,d1
    bls   2f
    moveq   #2,d0
    moveq   #90,d1
    bsr     SetMsg
    bra   3f
2:  sub.w   d1,Soul
    move.b  Rite,RiteNow
    add.w   d0,d0
    lea     RiteTab(pc),a0
    movea.l (a0,d0.w),a0
    jsr     (a0)
3:
    btst    #7,PadEdge                  | D: 12 soul for 16 sanity (p.3)
    beq   7f
    tst.b   SwapCd
    bne   7f
    cmpi.w  #96*256,San
    bcs   4f
    moveq   #7,d0
    bra   6f
4:  cmpi.w  #12*256,Soul
    bcc   5f
    moveq   #2,d0
    bra   6f
5:  subi.w  #12*256,Soul
    addi.w  #16*256,San
    cmpi.w  #MAXRES,San
    bls   51f
    move.w  #MAXRES,San
51: move.b  #120,SwapCd                 | 2 s
    moveq   #0x24,d0
    bsr     SndPut
    moveq   #5,d0
6:  moveq   #90,d1
    bsr     SetMsg
7:  rts

| The rites (p.5): Elder Pulse 14 soul; Hand 30 damage for 18; Eye 40 for 22;
| Necronomicon 60 for 35. The design calls them "area control, gate, screen
| strike" and says no more, so their shapes here are mine (BUILD_NOTES).
RiteCost:
    .word   14*256, 18*256, 22*256, 35*256
RiteTab:
    .long   RitePulse, RiteHand, RiteEye, RiteBook
RitePulse:
    move.b  #84,RiteCd                  | 1.4 s
    bra     ElderPulse
| d6 = how far ahead, in pixels -> d2,d3 = that point from his feet
RiteAhead:
    moveq   #0,d0
    move.b  Facing,d0
    add.w   d0,d0
    lea     DirX(pc),a0
    move.w  (a0,d0.w),d2
    muls    d6,d2
    asr.l   #8,d2
    move.w  DirY-DirX(a0,d0.w),d3
    muls    d6,d3
    asr.l   #8,d3
    move.l  PlayerX,d0
    asr.l   #8,d0
    add.w   d0,d2
    move.l  PlayerY,d0
    asr.l   #8,d0
    add.w   d0,d3
    cmpi.w  #40,d2
    bge   1f
    moveq   #40,d2
1:  cmpi.w  #280,d2
    ble   2f
    move.w  #280,d2
2:  rts
RiteHand:                               | a hand comes up 40 px ahead and closes
    move.b  #84,RiteCd
    move.b  #40,RiteT
    move.b  #20,CastT
    moveq   #40,d6
    bsr   RiteAhead
    cmpi.w  #74,d3
    bge   1f
    moveq   #74,d3
1:  cmpi.w  #208,d3
    ble   2f
    move.w  #208,d3
2:  move.w  d2,RiteX
    move.w  d3,RiteY
    moveq   #0x28,d0
    bra     SndPut
RiteEye:                                | an eye opens 44 px ahead and stays two seconds
    move.b  #150,RiteCd
    move.b  #138,RiteT
    move.b  #24,CastT
    moveq   #44,d6
    bsr   RiteAhead
    subi.w  #12,d3
    cmpi.w  #64,d3
    bge   1f
    moveq   #64,d3
1:  cmpi.w  #190,d3
    ble   2f
    move.w  #190,d3
2:  move.w  d2,RiteX
    move.w  d3,RiteY
    moveq   #0x28,d0
    bra     SndPut
RiteBook:                               | he kneels; the book opens over him
    move.b  #120,RiteCd
    move.b  #48,RiteT
    move.b  #36,KneelT
    clr.b   DashT
    move.l  PlayerX,d0
    asr.l   #8,d0
    move.w  d0,RiteX
    move.l  PlayerY,d0
    asr.l   #8,d0
    move.w  d0,RiteY
    moveq   #0x27,d0
    bra     SndPut

RiteStep:
    moveq   #0,d0
    move.b  RiteT,d0
    beq   9f
    subq.b  #1,d0
    move.b  d0,RiteT
    cmpi.b  #2,RiteNow
    beq   2f
    bhi   5f
    cmpi.b  #18,d0                      | the Hand closes: 30 damage inside 36 px, and what
    bne   9f                            | lives is held a second and a half
    move.w  RiteX,d2
    move.w  RiteY,d3
    subi.w  #12,d3
    move.l  #44*44,d4
    move.w  #300,d5
    moveq   #90,d6
    bra   8f
2:  cmpi.b  #118,d0                     | the Eye, open: hostile shots within 26 px are gone,
    bhi   9f                            | and at four moments it strikes: 40 damage inside 30 px
    cmpi.b  #16,d0
    bcs   9f
    move.w  RiteX,d2
    move.w  RiteY,d3
    lea     EShots,a1
    moveq   #N_ESHOT-1,d7
3:  tst.b   S_ON(a1)
    beq   4f
    move.l  S_X(a1),d4
    asr.l   #8,d4
    sub.w   d2,d4
    muls    d4,d4
    move.l  S_Y(a1),d1
    asr.l   #8,d1
    sub.w   d3,d1
    muls    d1,d1
    add.l   d1,d4
    cmpi.l  #26*26,d4
    bcc   4f
    clr.b   S_ON(a1)
4:  lea     S_SIZE(a1),a1
    dbra    d7,3b
    cmpi.b  #118,d0
    beq   41f
    cmpi.b  #88,d0
    beq   41f
    cmpi.b  #58,d0
    beq   41f
    cmpi.b  #28,d0
    bne   9f
41: move.l  #38*38,d4
    move.w  #400,d5
    moveq   #0,d6
    bra   8f
5:  cmpi.b  #30,d0                      | the Necronomicon: a page falls on everything alive,
    bne   7f                            | and twelve steps on each takes 60 damage
    lea     Enemies,a4
    moveq   #N_ENEMY-1,d7
6:  tst.b   E_TYPE(a4)
    beq   61f
    move.l  E_X(a4),d2
    asr.l   #8,d2
    move.l  E_Y(a4),d3
    asr.l   #8,d3
    subi.w  #12,d3
    moveq   #5,d0
    bsr     AddPart
61: lea     E_SIZE(a4),a4
    dbra    d7,6b
    rts
7:  cmpi.b  #18,d0
    bne   9f
    move.l  #0x7FFFFFFF,d4
    move.w  #600,d5
    moveq   #0,d6
8:  moveq   #0x29,d0
    bsr     SndPut
    bra     AreaHurt
9:  rts

| d3 = x step, d4 = y step (longs, 1/256 px). Each axis moves if its way is clear.
MovePlayer:
    move.l  PlayerX,d5
    add.l   d3,d5
    move.l  d5,d0
    asr.l   #8,d0
    cmpi.w  #12,d0                      | the design's bounds are x 12..308, y 34..211 (p.3);
                                        | this plate's sea wall and quays sit inside them
    blt   1f
    cmpi.w  #308,d0
    bgt   1f
    move.l  PlayerY,d1
    asr.l   #8,d1
    bsr     BoxFree
    bne   1f
    move.l  d5,PlayerX
1:  move.l  PlayerY,d5
    add.l   d4,d5
    move.l  d5,d1
    asr.l   #8,d1
    cmpi.w  #48,d1
    blt   2f
    cmpi.w  #211,d1
    bgt   2f
    move.l  PlayerX,d0
    asr.l   #8,d0
    bsr     BoxFree
    bne   2f
    move.l  d5,PlayerY
2:  rts

| Weapon figures (p.5): Webley 12 damage each 0.24 s at 190 px/s; Thompson 6 each
| 0.09 s at 210 px/s with a small spread. A second Thompson adds 20 % damage,
| a third 10 % rate. Damage is kept in tenths.
FireShot:
    moveq   #0,d6
    cmpi.b  #1,Weapon
    beq   3f
    bhi   7f
    move.w  #811,d5                     | Webley: 12 damage, 0.24 s, 190 px/s (p.5)
    move.w  #120,d2
    addi.w  #3686,FireCd
    bra   6f
3:  move.w  #1382,d0                    | Thompson: 6 damage, 0.09 s, 210 px/s, small spread
    cmpi.b  #3,WLevel
    bcs   5f
    move.w  #1257,d0
5:  add.w   d0,FireCd
    lea     RngFx,a0
    bsr     Rng
    ext.w   d0                          | spread: up to a quarter pixel a step sideways
    asr.w   #1,d0
    move.w  d0,d6
    move.w  #896,d5
    move.w  #60,d2
    cmpi.b  #2,WLevel
    bcs   6f
    move.w  #72,d2
6:  moveq   #110,d1
    bsr     FireOne
    bra   9f
7:  cmpi.b  #2,Weapon
    bne     FireEld
    move.w  #9984,d0                    | shotgun: 7 x 5 damage, 0.65 s, 170 px/s, limited
    cmpi.b  #3,WLevel                   | range (p.5): five pellets in a fan, gone after half
    bcs   71f                           | a second
    move.w  #9076,d0
71: add.w   d0,FireCd
    moveq   #4,d0
72: move.w  d0,-(sp)
    subq.w  #2,d0
    muls    #110,d0
    move.w  d0,d6
    move.w  #725,d5
    move.w  #70,d2
    cmpi.b  #2,WLevel
    bcs   73f
    move.w  #84,d2
73: moveq   #30,d1
    bsr     FireOne
    move.w  (sp)+,d0
    dbra    d0,72b
    moveq   #0,d0                       | the blast, 14 px out from the muzzle
    move.b  Facing,d0
    add.w   d0,d0
    lea     DirX(pc),a0
    move.w  (a0,d0.w),d2
    muls    #14,d2
    asr.l   #8,d2
    lea     DirY(pc),a0
    move.w  (a0,d0.w),d3
    muls    #14,d3
    asr.l   #8,d3
    lsr.w   #1,d0
    lea     TommyX,a0
    move.b  (a0,d0.w),d1
    ext.w   d1
    add.w   d1,d2
    move.b  MuzzleY-MuzzleX(a0,d0.w),d1
    ext.w   d1
    add.w   d1,d3
    move.l  PlayerX,d1
    asr.l   #8,d1
    add.w   d1,d2
    move.l  PlayerY,d1
    asr.l   #8,d1
    add.w   d1,d3
    moveq   #4,d0
    bsr     AddPart
9:  move.b  #4,FireFlash
    moveq   #0x21,d0
    bra     SndPut

| The three eldritch weapons (p.5). Levels work as the Thompson's do.
FireEld:
    cmpi.b  #6,Weapon
    beq     FireSym
    cmpi.b  #4,Weapon
    beq     FireWave
    bhi     FireFlame
    move.w  #4608,d0                    | Elder Sign Projector: 15 damage, 0.30 s, pierces one
    cmpi.b  #3,WLevel                   | enemy. 190 px/s is mine: the design gives no speed
    bcs   1f
    move.w  #4189,d0
1:  add.w   d0,FireCd
    moveq   #0,d6
    move.w  #811,d5
    move.w  #150,d2
    cmpi.b  #2,WLevel
    bcs   2f
    move.w  #180,d2
2:  moveq   #110,d1
    bsr     FireOne
    move.b  #4,FireFlash
    moveq   #0x21,d0
    bra     SndPut

FireWave:
    move.w  #6451,d0                    | Mi-Go Resonator: 10 damage, 0.42 s, a wide wave that
    cmpi.b  #3,WLevel                   | strikes three at most. 150 px/s for 0.8 s is mine
    bcs   1f
    move.w  #5865,d0
1:  add.w   d0,FireCd
    lea     Waves,a1
    moveq   #N_WAVE-1,d7
2:  tst.b   W_T(a1)
    beq   3f
    lea     W_SIZE(a1),a1
    dbra    d7,2b
    rts
3:  move.b  #48,W_T(a1)
    move.b  #3,W_N(a1)
    st      W_HIT(a1)
    st      W_HIT+1(a1)
    st      W_HIT+2(a1)
    move.w  #100,W_DMG(a1)
    cmpi.b  #2,WLevel
    bcs   4f
    move.w  #120,W_DMG(a1)
4:  moveq   #0,d0
    move.b  Facing,d0
    move.b  d0,W_DIR(a1)
    lea     TommyX,a0
    move.b  (a0,d0.w),d1
    ext.w   d1
    ext.l   d1
    lsl.l   #8,d1
    add.l   PlayerX,d1
    move.l  d1,W_X(a1)
    move.b  MuzzleY-MuzzleX(a0,d0.w),d1
    ext.w   d1
    ext.l   d1
    lsl.l   #8,d1
    add.l   PlayerY,d1
    move.l  d1,W_Y(a1)
    add.w   d0,d0
    lea     DirX(pc),a0
    move.w  (a0,d0.w),d1
    muls    #640,d1
    asr.l   #8,d1
    move.w  d1,W_VX(a1)
    move.w  DirY-DirX(a0,d0.w),d1
    muls    #640,d1
    asr.l   #8,d1
    move.w  d1,W_VY(a1)
    move.b  #4,FireFlash
    moveq   #0x29,d0
    bra     SndPut

| A wave flies through the furniture and stops at the room's edge. Each looks
| for bodies every other step: 18 px either way from its middle.
WaveStep:
    lea     Waves,a1
    moveq   #N_WAVE-1,d6
1:  tst.b   W_T(a1)
    beq   8f
    subq.b  #1,W_T(a1)
    beq   8f
    move.w  W_VX(a1),d0
    ext.l   d0
    add.l   d0,W_X(a1)
    move.w  W_VY(a1),d0
    ext.l   d0
    add.l   d0,W_Y(a1)
    move.l  W_X(a1),d2
    asr.l   #8,d2
    move.l  W_Y(a1),d3
    asr.l   #8,d3
    cmpi.w  #6,d2
    blt   7f
    cmpi.w  #313,d2
    bgt   7f
    cmpi.w  #28,d3
    blt   7f
    cmpi.w  #218,d3
    bgt   7f
    move.w  Tick+2,d0
    add.w   d6,d0
    btst    #0,d0
    bne   8f
    lea     Enemies,a4
    moveq   #0,d7
2:  tst.b   E_TYPE(a4)
    beq   5f
    move.l  E_X(a4),d0
    asr.l   #8,d0
    sub.w   d2,d0
    addi.w  #18,d0
    cmpi.w  #36,d0
    bhi   5f
    move.l  E_Y(a4),d0
    asr.l   #8,d0
    subi.w  #12,d0
    sub.w   d3,d0
    addi.w  #18,d0
    cmpi.w  #36,d0
    bhi   5f
    cmp.b   W_HIT+1(a1),d7              | not the same body twice
    beq   5f
    cmp.b   W_HIT+2(a1),d7
    beq   5f
    moveq   #0,d0
    move.b  W_N(a1),d0
    move.b  d7,W_HIT-1(a1,d0.w)
    move.w  W_DMG(a1),d0
    bsr     OccDmg
    bsr     WDmg
    bsr     HurtEnemy
    subq.b  #1,W_N(a1)
    beq   7f
5:  lea     E_SIZE(a4),a4
    addq.w  #1,d7
    cmpi.w  #N_ENEMY,d7
    bne   2b
    bra   8f
7:  clr.b   W_T(a1)
8:  lea     W_SIZE(a1),a1
    dbra    d6,1b
    rts

FireFlame:
    move.w  #2150,d0                    | Black Flame: 4 damage, 0.14 s, short range; what it
    cmpi.b  #3,WLevel                   | touches burns for 2 s (p.5). The reach, 46 px by
    bcs   1f                            | 14 either side, is the drawn flame's
    move.w  #1955,d0
1:  add.w   d0,FireCd
    move.b  #4,FireFlash
    moveq   #0,d0
    move.b  Facing,d0
    lea     TommyX,a0
    move.b  (a0,d0.w),d2
    ext.w   d2
    move.b  MuzzleY-MuzzleX(a0,d0.w),d3
    ext.w   d3
    move.l  PlayerX,d1
    asr.l   #8,d1
    add.w   d1,d2
    move.l  PlayerY,d1
    asr.l   #8,d1
    add.w   d1,d3                       | d2,d3 = the flame's root
    add.w   d0,d0
    lea     DirX(pc),a0
    move.w  (a0,d0.w),d4                | d4,d5 = its heading, 256 long
    move.w  DirY-DirX(a0,d0.w),d5
    moveq   #40,d6
    cmpi.b  #2,WLevel
    bcs   2f
    moveq   #48,d6
2:  lea     Enemies,a4
    moveq   #N_ENEMY-1,d7
3:  tst.b   E_TYPE(a4)
    beq   6f
    move.l  E_X(a4),d0
    asr.l   #8,d0
    sub.w   d2,d0
    movea.w d0,a2
    move.l  E_Y(a4),d1
    asr.l   #8,d1
    subi.w  #12,d1
    sub.w   d3,d1
    movea.w d1,a3
    muls    d4,d0
    muls    d5,d1
    add.l   d1,d0                       | how far along the flame
    cmpi.l  #-4*256,d0
    blt   6f
    cmpi.l  #46*256,d0
    bgt   6f
    move.w  a2,d0
    move.w  a3,d1
    muls    d5,d0
    muls    d4,d1
    sub.l   d1,d0                       | how far to its side
    bpl   4f
    neg.l   d0
4:  cmpi.l  #14*256,d0
    bgt   6f
    move.w  d6,d0
    bsr     OccDmg
    bsr     WDmg
    bsr     HurtCore
    tst.b   E_TYPE(a4)
    beq   6f
    move.b  #120,E_BURN(a4)
6:  lea     E_SIZE(a4),a4
    dbra    d7,3b
    move.b  Tick+3,d0
    andi.b  #0x18,d0
    bne   7f
    moveq   #0x25,d0
    bsr     SndPut
7:  rts

| One shot from the muzzle of the drawn gun. d5 = speed, d6 = sideways spread,
| d2 = damage, d1 = steps it lives. Nothing happens if all 48 are flying.
FireOne:
    lea     PShots,a1
    moveq   #N_PSHOT-1,d7
1:  tst.b   S_ON(a1)
    beq   2f
    lea     S_SIZE(a1),a1
    dbra    d7,1b
    rts
2:  cmpi.b  #3,Weapon                   | the Elder Sign's bolt is occult
    bne   768f
    move.w  d2,d0
    bsr     OccDmg
    move.w  d0,d2
768: move.w d2,S_DMG(a1)
    move.b  d1,S_LIFE(a1)
    moveq   #0,d0
    move.b  Facing,d0
    add.w   d0,d0
    lea     DirX(pc),a0
    move.w  (a0,d0.w),d3
    lea     DirY(pc),a0
    move.w  (a0,d0.w),d4
    lsr.w   #1,d0
    lea     MuzzleX,a0
    tst.b   Weapon
    beq   91f
    lea     TommyX,a0
91: move.b  (a0,d0.w),d1
    ext.w   d1
    ext.l   d1
    lsl.l   #8,d1
    add.l   PlayerX,d1
    move.l  d1,S_X(a1)
    move.b  MuzzleY-MuzzleX(a0,d0.w),d1
    ext.w   d1
    ext.l   d1
    lsl.l   #8,d1
    add.l   PlayerY,d1
    move.l  d1,S_Y(a1)
    move.w  d3,d0
    muls    d5,d0
    asr.l   #8,d0
    move.w  d4,d1
    muls    d6,d1
    asr.l   #8,d1
    sub.w   d1,d0
    move.w  d0,S_VX(a1)
    move.w  d4,d0
    muls    d5,d0
    asr.l   #8,d0
    move.w  d3,d1
    muls    d6,d1
    asr.l   #8,d1
    add.w   d1,d0
    move.w  d0,S_VY(a1)
    move.b  #1,S_ON(a1)
    cmpi.b  #3,Weapon
    bne   92f
    move.b  #2,S_ON(a1)                 | an Elder Sign goes through the first thing it hits
92: move.w  #SPR_PSHOT+N_PSHOT-1,d0     | its picture: the bullet, tracer or pellet, turned
    sub.w   d7,d0                       | the way he faces
    lsl.w   #6,d0
    move.w  d0,(a5)
    moveq   #0,d0
    move.b  Facing,d0
    lea     FaceRow,a0
    moveq   #0,d1
    move.b  (a0,d0.w),d1
    moveq   #0,d0
    move.b  Facing,d0
    lea     FaceFlip,a0
    moveq   #0,d7
    move.b  (a0,d0.w),d7
    cmpi.b  #1,Weapon
    beq   93f
    bhi   94f
    addi.w  #T_BULLET,d1
    ori.w   #PAL_BULLET<<8,d7
    bra   95f
93: addi.w  #T_TRACER,d1
    ori.w   #PAL_TRACER<<8,d7
    bra   95f
94: cmpi.b  #3,Weapon
    bne   96f
    addi.w  #T_SIGN,d1
    ori.w   #PAL_SIGN<<8,d7
    bra   95f
96: move.w  #T_PELLET,d1
    move.w  #PAL_PELLET<<8,d7
95: move.w  d1,2(a5)
    move.w  d7,2(a5)
    rts

| Elder Pulse: 24 damage to everything within 56 px (p.5)
ElderPulse:
    move.b  #14,PulseT
    move.l  PlayerX,d2
    asr.l   #8,d2
    move.l  PlayerY,d3
    asr.l   #8,d3
    subi.w  #12,d3
    move.w  d2,PulseX
    move.w  d3,PulseY
    lea     Enemies,a4
    moveq   #N_ENEMY-1,d7
1:  tst.b   E_TYPE(a4)
    beq   2f
    move.l  E_X(a4),d0
    asr.l   #8,d0
    sub.w   d2,d0
    muls    d0,d0
    move.l  E_Y(a4),d1
    asr.l   #8,d1
    subi.w  #12,d1
    sub.w   d3,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #64*64,d0                   | 56 plus the body's own 8
    bcc   2f
    move.w  #240,d0
    bsr     OccDmg
    bsr     HurtEnemy
2:  lea     E_SIZE(a4),a4
    dbra    d7,1b
    lea     EShots,a1                   | the pulse also clears hostile shots in reach
    moveq   #N_ESHOT-1,d7
3:  tst.b   S_ON(a1)
    beq   4f
    move.l  S_X(a1),d0
    asr.l   #8,d0
    sub.w   d2,d0
    muls    d0,d0
    move.l  S_Y(a1),d1
    asr.l   #8,d1
    sub.w   d3,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #56*56,d0
    bcc   4f
    clr.b   S_ON(a1)
4:  lea     S_SIZE(a1),a1
    dbra    d7,3b
    moveq   #0x29,d0
    bra     SndPut

| ------------------------------------------------------------------ the investigator's shots
PShotStep:
    lea     PShots,a1
    moveq   #N_PSHOT-1,d7
1:  tst.b   S_ON(a1)
    beq   4f
    subq.b  #1,S_LIFE(a1)
    beq   3f
    move.w  S_VX(a1),d0
    ext.l   d0
    add.l   d0,S_X(a1)
    move.w  S_VY(a1),d0
    ext.l   d0
    add.l   d0,S_Y(a1)
    move.l  S_X(a1),d2
    asr.l   #8,d2
    move.l  S_Y(a1),d3
    asr.l   #8,d3
    cmpi.w  #6,d2
    blt   3f
    cmpi.w  #313,d2
    bgt   3f
    cmpi.w  #28,d3
    blt   3f
    cmpi.w  #218,d3
    bgt   3f
    move.w  d2,d0
    move.w  d3,d1
    bsr     SolidAt
    bne   2f
    tst.b   GrowOn                      | a growth is up: it stops a shot before any body does
    beq   816f
    bsr     ShotGrow
    bne   2f
816: bsr   ShotHit
    beq   4f
    cmpi.b  #2,d0
    beq   3f
2:  moveq   #2,d0                       | a small spark where it stopped
    bsr     AddPart
3:  clr.b   S_ON(a1)
4:  lea     S_SIZE(a1),a1
    dbra    d7,1b
    rts

| d2,d3 = the shot's pixel, a1 = the shot. Looks in the 3 by 3 cells round it.
| Z clear when it hit an enemy.
ShotHit:
    movem.l d4-d7/a2-a4,-(sp)
    move.w  d2,d4
    lsr.w   #4,d4
    move.w  d4,d6
    addq.w  #1,d6
    cmpi.w  #19,d6
    bls   1f
    moveq   #19,d6
1:  subq.w  #1,d4
    bpl   2f
    moveq   #0,d4
2:  sub.w   d4,d6                       | columns - 1
    move.w  d3,d5
    lsr.w   #4,d5
    move.w  d5,d7
    addq.w  #1,d7
    cmpi.w  #13,d7
    bls   3f
    moveq   #13,d7
3:  subq.w  #1,d5
    bpl   4f
    moveq   #0,d5
4:  sub.w   d5,d7                       | rows - 1
    mulu    #20,d5
    add.w   d4,d5
    lea     GridHead,a0
    adda.w  d5,a0
    lea     GridNext,a3
5:  movea.l a0,a2
    move.w  d6,d5
6:  moveq   #0,d0
    move.b  (a2)+,d0
7:  cmpi.b  #0xFF,d0
    beq   9f
    move.w  d0,d1
    lsl.w   #5,d1
    lea     Enemies,a4
    adda.w  d1,a4
    tst.b   E_TYPE(a4)
    beq   8f
    move.b  S_ON(a1),d1                 | an Elder Sign does not strike the one it went through
    subi.b  #0x40,d1
    cmp.b   d0,d1
    beq   8f
    move.l  E_X(a4),d1                  | body: 9 px either side, 26 px tall
    asr.l   #8,d1
    sub.w   d2,d1
    addi.w  #9,d1
    cmpi.w  #18,d1
    bhi   8f
    move.l  E_Y(a4),d1
    asr.l   #8,d1
    sub.w   d3,d1
    subq.w  #1,d1
    cmpi.w  #25,d1
    bhi   8f
    move.w  d0,-(sp)
    move.w  S_DMG(a1),d0
    bsr     WDmg
    bsr     HurtEnemy
    move.w  (sp)+,d0
    cmpi.b  #2,S_ON(a1)                 | S_ON 2: an Elder Sign that has not gone through
    bne   11f                           | anything yet. It flies on, remembering whom it hit
    addi.b  #0x40,d0
    move.b  d0,S_ON(a1)
    moveq   #0,d0
    bra   10f
11: moveq   #1,d0
    tst.b   E_TYPE(a4)                  | 2 when it died of it: the shot then leaves no
    bne   10f                           | splash over its dying
    moveq   #2,d0
    bra   10f
8:  move.b  (a3,d0.w),d0
    bra   7b
9:  dbra    d5,6b
    lea     20(a0),a0
    dbra    d7,5b
    moveq   #0,d0
10: movem.l (sp)+,d4-d7/a2-a4
    rts

| ------------------------------------------------------------------ enemies
EnemyStep:
    lea     Enemies,a4
    moveq   #0,d7
EnemyLoop:
    move.b  E_TYPE(a4),d0
    beq     EnemyNext
    tst.b   E_FLASH(a4)
    beq   1f
    subq.b  #1,E_FLASH(a4)
1:  tst.b   E_BURN(a4)                  | alight: 1 damage every third of a second for two
    beq   14f                           | seconds (p.5)
    subq.b  #1,E_BURN(a4)
    moveq   #0,d1
    move.b  E_BURN(a4),d1
    divu    #20,d1
    swap    d1
    tst.w   d1
    bne   14f
    moveq   #10,d0
    bsr     HurtCore
    move.b  E_TYPE(a4),d0
    beq     EnemyNext
14: tst.b   E_STUN(a4)                  | held by the Hand
    beq   15f
    subq.b  #1,E_STUN(a4)
    bra     EnemyNext
15: tst.b   SlowNow                     | the Dreamstone: three steps in ten are lost (p.4: 30 %)
    bne     EnemyNext
    cmpi.b  #2,d0
    beq   Cultist
    cmpi.b  #3,d0
    beq   MiGo
    cmpi.b  #4,d0
    beq   Shoggoth
    cmpi.b  #6,d0
    beq   Horror
    cmpi.b  #7,d0
    beq   StarSpawn

    subq.b  #1,E_AIT(a4)                | Deep One, or a Shoggoth blob: walks at the
    bpl     EnemyMove                   | investigator (p.5)
    move.b  #7,E_AIT(a4)
    move.w  #SPD_DEEP,d2
    cmpi.b  #8,d0
    bne   731f
    move.w  #SPD_COPY,d2
731: cmpi.b #5,d0
    bne   12f
    move.w  #SPD_BLOB,d2
12: bsr     AimEnemy
    bra     EnemyMove

Shoggoth:                               | creeps up, lashes, and splits when it should die (p.5)
    move.b  E_STATE(a4),d0
    bne   3f
    subq.b  #1,E_AIT(a4)
    bpl     EnemyMove
    move.b  #7,E_AIT(a4)
    move.w  #SPD_SHOG,d2
    bsr     AimEnemy
    cmpi.w  #32,d3
    bcc     EnemyMove
    move.b  #1,E_STATE(a4)              | close: the lash, 0.4 s, eight pictures
    move.w  #24,E_T(a4)
    clr.l   E_VX(a4)
    move.l  PlayerX,d0                  | the pseudopod goes the investigator's way
    cmp.l   E_X(a4),d0
    sgt     E_FLIP(a4)
    bra     EnemyMove
3:  subq.w  #1,E_T(a4)
    cmpi.b  #1,d0
    bne   5f
    cmpi.w  #10,E_T(a4)                 | full reach: 10 vitality to anyone within 36 px
    bne   4f
    move.l  E_X(a4),d0
    sub.l   PlayerX,d0
    asr.l   #8,d0
    muls    d0,d0
    move.l  E_Y(a4),d1
    sub.l   PlayerY,d1
    asr.l   #8,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #36*36,d0
    bcc   4f
    tst.b   Invuln
    bne   4f
    move.w  #LASH_DMG*256,d0
    moveq   #39,d1
    bsr     HurtPlayer
4:  tst.w   E_T(a4)
    bne     EnemyMove
    clr.b   E_STATE(a4)
    move.b  #24,E_AIT(a4)               | a breath before it comes on again
    bra     EnemyMove
5:  tst.w   E_T(a4)                     | tearing in two: when the pictures run out, two
    bne     EnemyMove                   | blobs of 20 HP stand where it was, if a slot is free
    move.b  #5,E_TYPE(a4)
    clr.b   E_STATE(a4)
    clr.b   E_AIT(a4)
    clr.w   E_ANIM(a4)
    move.w  #200,E_HP(a4)
    move.l  E_X(a4),d0
    asr.l   #8,d0
    subi.w  #17,d0
    move.l  E_Y(a4),d1
    asr.l   #8,d1
    bsr     SolidAt
    bne   50f
    subi.l  #10<<8,E_X(a4)
50: lea     Enemies,a1
    moveq   #N_ENEMY-1,d1
51: tst.b   E_TYPE(a1)
    beq   52f
    lea     E_SIZE(a1),a1
    dbra    d1,51b
    bra     EnemyMove
52: movea.l a1,a0
    moveq   #E_SIZE/4-1,d0
53: clr.l   (a0)+
    dbra    d0,53b
    move.b  #5,E_TYPE(a1)
    move.w  #200,E_HP(a1)
    move.l  E_X(a4),E_X(a1)
    move.l  E_Y(a4),E_Y(a1)
    move.l  E_X(a1),d0
    asr.l   #8,d0
    addi.w  #27,d0
    move.l  E_Y(a1),d1
    asr.l   #8,d1
    bsr     SolidAt
    bne     EnemyMove
    addi.l  #20<<8,E_X(a1)
    bra     EnemyMove

Horror:                                 | flies in, coils for 0.6 s, charges (p.5)
    move.b  E_STATE(a4),d0
    bne   2f
    subq.b  #1,E_AIT(a4)
    bpl     EnemyMove
    move.b  #7,E_AIT(a4)
    move.w  #SPD_HORROR,d2
    bsr     AimEnemy
    cmpi.w  #100,d3
    bcc     EnemyMove
    move.b  #1,E_STATE(a4)
    move.w  #36,E_T(a4)
    clr.l   E_VX(a4)
    bra     EnemyMove
2:  subq.w  #1,E_T(a4)
    cmpi.b  #2,d0
    beq   4f
    bhi   6f
    tst.w   E_T(a4)                     | coiled: when the time is up it goes for where he
    bne     EnemyMove                   | stands at that moment, in a straight line
    move.w  #SPD_CHARGE,d2
    bsr     AimEnemy
    move.b  #2,E_STATE(a4)
    move.w  #24,E_T(a4)
    moveq   #0x25,d0
    bsr     SndPut
    bra     EnemyMove
4:  move.l  E_X(a4),d0                  | the charge: 12 vitality to anyone it passes through
    sub.l   PlayerX,d0
    asr.l   #8,d0
    muls    d0,d0
    move.l  E_Y(a4),d1
    sub.l   PlayerY,d1
    asr.l   #8,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #14*14,d0
    bcc   5f
    tst.b   Invuln
    bne   5f
    move.w  #HORR_DMG*256,d0
    moveq   #39,d1
    bsr     HurtPlayer
5:  tst.w   E_T(a4)
    bne     EnemyMove
    move.b  #3,E_STATE(a4)              | spent: it hangs there a while (HORR_REST)
    move.w  #HORR_REST,E_T(a4)
    clr.l   E_VX(a4)
    bra     EnemyMove
6:  tst.w   E_T(a4)
    bne     EnemyMove
    clr.b   E_STATE(a4)
    clr.b   E_AIT(a4)
    bra     EnemyMove

StarSpawn:                              | walks in; slams for a line of tentacles, roars close up (p.5)
    move.b  E_STATE(a4),d0
    bne   3f
    tst.w   E_T(a4)                     | a breath between attacks
    beq   1f
    subq.w  #1,E_T(a4)
1:  subq.b  #1,E_AIT(a4)
    bpl     EnemyMove
    move.b  #7,E_AIT(a4)
    move.w  #SPD_SPAWN,d2
    bsr     AimEnemy
    tst.w   E_T(a4)
    bne     EnemyMove
    cmpi.w  #130,d3
    bcc     EnemyMove
    moveq   #1,d0                       | the slam
    cmpi.w  #48,d3
    bcc   2f
    moveq   #2,d0                       | close: the roar
2:  move.b  d0,E_STATE(a4)
    move.w  #48,E_T(a4)
    clr.l   E_VX(a4)
    move.l  PlayerX,d0
    cmp.l   E_X(a4),d0
    sgt     E_FLIP(a4)
    bra     EnemyMove
3:  subq.w  #1,E_T(a4)
    cmpi.b  #2,d0
    beq   5f
    bhi   7f
    cmpi.w  #24,E_T(a4)                 | the fists land: tentacles in a line towards him
    bne   6f
    bsr     TentLine
    bra   6f
5:  cmpi.w  #27,E_T(a4)                 | the roar at its widest: 12 sanity inside 60 px
    bne   6f
    move.l  E_X(a4),d0
    sub.l   PlayerX,d0
    asr.l   #8,d0
    muls    d0,d0
    move.l  E_Y(a4),d1
    sub.l   PlayerY,d1
    asr.l   #8,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #60*60,d0
    bcc   6f
    tst.b   Invuln
    bne   6f
    move.w  #12*256,d0
    bsr     PsyHit
    beq   6f
51: move.b  #20,Invuln
    moveq   #0x26,d0
    bsr     SndPut
6:  tst.w   E_T(a4)
    bne     EnemyMove
    clr.b   E_STATE(a4)
    move.w  #90,E_T(a4)
    bra     EnemyMove
7:  tst.w   E_T(a4)                     | fallen: the heap lies there until its pictures run out
    bne     EnemyMove
    clr.b   E_TYPE(a4)
    bra     EnemyNext

| a4 = the Star-spawn. Five of the eight tentacles, 22 px apart, the first a step and a half
| out, each coming up 5 steps after the one before. None inside a wall.
TentLine:
    movem.l d2-d7/a1,-(sp)
    lea     Tents,a1
    moveq   #N_TENT-1,d3
1:  tst.w   TN_T(a1)                    | the last line is still up: no second one
    bne   9f
    addq.l  #TN_SIZE,a1
    dbra    d3,1b
    move.l  E_X(a4),d0
    asr.l   #8,d0
    move.l  E_Y(a4),d1
    asr.l   #8,d1
    move.w  d0,d6
    move.w  d1,d7
    move.l  PlayerX,d4
    asr.l   #8,d4
    move.l  PlayerY,d5
    asr.l   #8,d5
    moveq   #22,d2
    bsr     Aim
    move.w  d0,d4
    move.w  d1,d5
    add.w   d4,d6
    add.w   d5,d7
    asr.w   #1,d0
    add.w   d0,d6
    asr.w   #1,d1
    add.w   d1,d7
    lea     Tents,a1
    moveq   #4,d3
    moveq   #40,d2
2:  cmpi.w  #24,d6
    blt   3f
    cmpi.w  #296,d6
    bgt   3f
    cmpi.w  #214,d7
    bgt   3f
    move.w  d6,d0
    move.w  d7,d1
    bsr     SolidAt
    bne   3f
    move.w  d2,TN_T(a1)
    move.w  d6,TN_X(a1)
    move.w  d7,TN_Y(a1)
    tst.w   d4
    smi     TN_FLIP(a1)
3:  addq.w  #5,d2
    add.w   d4,d6
    add.w   d5,d7
    addq.l  #TN_SIZE,a1
    dbra    d3,2b
    moveq   #0x28,d0
    bsr     SndPut
9:  movem.l (sp)+,d2-d7/a1
    rts

Cultist:                                | stops, warns, shoots (p.5)
    move.b  E_STATE(a4),d0
    bne   2f
    subq.b  #1,E_AIT(a4)
    bpl     EnemyMove
    move.b  #7,E_AIT(a4)
    move.w  #SPD_CULT,d2
    bsr     AimEnemy
    move.w  d7,d0                       | each stands off at its own range, 64 to 127 px, so
    andi.w  #7,d0                       | a crowd of them strings out instead of piling up
    mulu    #9,d0
    addi.w  #64,d0
    cmp.w   d0,d3
    bcs   15f
    addi.w  #24,d0
    cmp.w   d0,d3
    bcs     EnemyMove
    move.w  E_VX(a4),d0                 | still far: half bear left of the line, half right
    move.w  E_VY(a4),d1
    asr.w   #1,d0
    asr.w   #1,d1
    btst    #3,d7
    beq   11f
    neg.w   d0
    neg.w   d1
11: move.w  E_VX(a4),d2
    sub.w   d1,d2
    move.w  E_VY(a4),d5
    add.w   d0,d5
    muls    #229,d2
    asr.l   #8,d2
    muls    #229,d5
    asr.l   #8,d5
    move.w  d2,E_VX(a4)
    move.w  d5,E_VY(a4)
    bra     EnemyMove
15: move.b  #1,E_STATE(a4)              | in range: stand and warn for 0.6 s
    move.w  #36,E_T(a4)
    clr.l   E_VX(a4)
    bra     EnemyMove
2:  subq.w  #1,E_T(a4)
    bne     EnemyMove
    cmpi.b  #1,d0
    bne   3f
    bsr     CultistFire
    move.b  #2,E_STATE(a4)
    move.w  #80,E_T(a4)
    bra     EnemyMove
3:  clr.b   E_STATE(a4)
    clr.b   E_AIT(a4)

MiGo:                                   | comes round the side, gathers, pulses the mind (p.5)
    move.b  E_STATE(a4),d0
    bne   3f
    subq.b  #1,E_AIT(a4)
    bpl     EnemyMove
    move.b  #7,E_AIT(a4)
    move.w  #SPD_MIGO,d2
    bsr     AimEnemy
    cmpi.w  #46,d3
    bcs   2f
    move.w  E_VX(a4),d0                 | far off: 45 degrees off the straight line, the
    move.w  E_VY(a4),d1                 | side fixed by its slot
    btst    #0,d7
    beq   1f
    neg.w   d0
    neg.w   d1
1:  move.w  E_VX(a4),d2
    sub.w   d1,d2
    move.w  E_VY(a4),d5
    add.w   d0,d5
    muls    #181,d2
    asr.l   #8,d2
    muls    #181,d5
    asr.l   #8,d5
    move.w  d2,E_VX(a4)
    move.w  d5,E_VY(a4)
    bra     EnemyMove
2:  move.b  #1,E_STATE(a4)              | close: it hangs still and gathers for 0.6 s
    move.w  #36,E_T(a4)
    clr.l   E_VX(a4)
    bra     EnemyMove
3:  subq.w  #1,E_T(a4)
    cmpi.b  #1,d0
    bne   5f
    tst.w   E_T(a4)
    bne     EnemyMove
    lea     MRings,a0                   | the pulse: a ring that opens for 10 steps
    moveq   #N_MRING-1,d1
4:  tst.b   R_T(a0)
    beq   41f
    addq.l  #R_SIZE,a0
    dbra    d1,4b
    move.w  #1,E_T(a4)                  | both rings in use: hold the pose a step longer
    bra     EnemyMove
41: move.b  #10,R_T(a0)
    move.l  E_X(a4),d0
    asr.l   #8,d0
    move.w  d0,R_X(a0)
    move.l  E_Y(a4),d0
    asr.l   #8,d0
    subi.w  #18,d0
    move.w  d0,R_Y(a0)
    move.b  #2,E_STATE(a4)
    move.w  #90,E_T(a4)
    moveq   #0x29,d0
    bsr     SndPut
    bra     EnemyMove
5:  cmpi.w  #60,E_T(a4)                 | the pose held half a second, then it backs away
    bne   6f
    move.w  #SPD_MIGO,d2
    bsr     AimEnemy
    neg.w   E_VX(a4)
    neg.w   E_VY(a4)
6:  tst.w   E_T(a4)
    bne     EnemyMove
    clr.b   E_STATE(a4)
    clr.b   E_AIT(a4)

EnemyMove:
    move.w  E_VX(a4),d3
    move.w  E_VY(a4),d4
    tst.w   d3                          | the cultist's frames face left
    beq   3f
    sgt     E_FLIP(a4)
3:  move.l  E_X(a4),d5
    asr.l   #8,d5
    move.l  E_Y(a4),d6
    asr.l   #8,d6
    move.w  Tick+2,d0                   | neighbours in the same cell push apart. Each looks on
    add.w   d7,d0                       | every other step, at no more than six of the others,
    btst    #0,d0                       | so that a pile of forty costs no more than a line of them
    bne   9f
    movea.w #6,a1
    move.w  d5,d0
    lsr.w   #4,d0
    move.w  d6,d1
    subi.w  #12,d1
    lsr.w   #4,d1
    mulu    #20,d1
    add.w   d0,d1
    lea     GridHead,a0
    lea     GridNext,a3
    moveq   #0,d0
    move.b  (a0,d1.w),d0
4:  cmpi.b  #0xFF,d0
    beq   9f
    cmp.w   d7,d0
    beq   8f
    move.w  d0,d1
    lsl.w   #5,d1
    lea     Enemies,a2
    adda.w  d1,a2
    tst.b   E_TYPE(a2)
    beq   8f
    move.l  E_X(a2),d1
    asr.l   #8,d1
    neg.w   d1
    add.w   d5,d1                       | how far right of the other
    addi.w  #11,d1
    cmpi.w  #22,d1
    bhi   8f
    subi.w  #11,d1
    move.l  E_Y(a2),d2
    asr.l   #8,d2
    neg.w   d2
    add.w   d6,d2
    addq.w  #8,d2
    cmpi.w  #16,d2
    bhi   8f
    subq.w  #8,d2
    tst.w   d1
    bgt   6f
    blt   5f
    cmp.w   d0,d7
    bhi   6f
5:  subi.w  #300,d3
    bra   7f
6:  addi.w  #300,d3
7:  tst.w   d2
    beq   8f
    bgt   71f
    subi.w  #220,d4
    bra   8f
71: addi.w  #220,d4
8:  move.b  (a3,d0.w),d0
    subq.w  #1,a1
    move.w  a1,d1
    bne   4b
9:
    ext.l   d3
    ext.l   d4
    cmpi.b  #3,E_TYPE(a4)
    beq   95f
    cmpi.b  #6,E_TYPE(a4)
    bne   90f
95: add.l   E_X(a4),d3                  | a Mi-Go or a Hunting Horror flies: only the room's walls stop it
    cmpi.l  #20<<8,d3
    bge   91f
    move.l  #20<<8,d3
91: cmpi.l  #300<<8,d3
    ble   92f
    move.l  #300<<8,d3
92: move.l  d3,E_X(a4)
    add.l   E_Y(a4),d4
    cmpi.l  #58<<8,d4
    bge   93f
    move.l  #58<<8,d4
93: cmpi.l  #211<<8,d4
    ble   94f
    move.l  #211<<8,d4
94: move.l  d4,E_Y(a4)
    bra   77f                           | and its wings never stop
90: move.w  d3,d0                       | in the open, with a step of two pixels or less, no
    addi.w  #512,d0                     | wall can be reached: the map's bit 1 is clear where
    cmpi.w  #1024,d0                    | no solid cell is within a cell of the feet
    bhi   749f
    move.w  d4,d0
    addi.w  #512,d0
    cmpi.w  #1024,d0
    bhi   749f
    move.w  d5,d0
    lsr.w   #3,d0
    move.w  d6,d1
    lsr.w   #3,d1
    mulu    #40,d1
    add.w   d0,d1
    movea.l SolidPtr,a0
    tst.b   (a0,d1.w)
    bne   749f
    add.l   d3,E_X(a4)
    add.l   d4,E_Y(a4)
    bra   7f
749: moveq  #0,d2                       | set when the sideways move was blocked
    bsr     EnemyTryX
    beq   3f
    moveq   #1,d2                       | blocked: go round, up or down
    tst.l   d4
    bmi   2f
    move.l  #200,d4
    bra   3f
2:  move.l  #-200,d4
3:  bsr     EnemyTryY
    beq   7f
    tst.b   d2
    bne   7f
    tst.l   d3                          | blocked up or down: go round sideways
    bmi   5f
    move.l  #200,d3
    bra   6f
5:  move.l  #-200,d3
6:  bsr     EnemyTryX
7:
    tst.l   E_VX(a4)                    | standing (only pushed about): no walk frames
    beq   EnemyAnim
77: addq.w  #1,E_ANIM(a4)               | six walk frames, six steps each;
    moveq   #36,d0
    cmpi.b  #8,E_TYPE(a4)
    beq   78f
    cmpi.b  #4,E_TYPE(a4)
    bcs   78f
    moveq   #48,d0                      | the Shoggoth's creep and the Star-spawn's walk have eight
    cmpi.b  #6,E_TYPE(a4)
    bne   78f
    moveq   #30,d0                      | the Hunting Horror's flight has five
78: cmp.w   E_ANIM(a4),d0
    bhi   EnemyAnim
    clr.w   E_ANIM(a4)

EnemyAnim:
    cmpi.b  #5,E_TYPE(a4)
    beq   BlobTouch
    cmpi.b  #8,E_TYPE(a4)
    beq     CopyTouch
    cmpi.b  #1,E_TYPE(a4)               | a Deep One's touch: 10 vitality, then
    bne   EnemyNext                     | 0.65 s untouchable (p.3, p.5)
    tst.w   E_T(a4)                     | the strike pose runs out
    beq   1f
    subq.w  #1,E_T(a4)
1:  move.l  E_X(a4),d0
    sub.l   PlayerX,d0
    asr.l   #8,d0
    move.w  d0,d1                       | more than 28 px off sideways: not close, and no sums
    addi.w  #28,d1
    cmpi.w  #56,d1
    bls   750f
    sf      E_STATE(a4)
    bra     EnemyNext
750: muls   d0,d0
    move.l  E_Y(a4),d1
    sub.l   PlayerY,d1
    asr.l   #8,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #28*28,d0                   | close: it draws its claws back
    scs     E_STATE(a4)
    cmpi.l  #15*15,d0                   | hurt circle 7 plus the body's 8
    bcc   EnemyNext
    tst.b   Invuln
    bne   EnemyNext
    move.w  #14,E_T(a4)
    move.w  #10*256,d0
    moveq   #39,d1
    bsr     HurtPlayer
    bra   EnemyNext

BlobTouch:                              | a blob's touch: 5 vitality (my figure)
    move.l  E_X(a4),d0
    sub.l   PlayerX,d0
    asr.l   #8,d0
    muls    d0,d0
    move.l  E_Y(a4),d1
    sub.l   PlayerY,d1
    asr.l   #8,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #13*13,d0
    bcc   EnemyNext
    tst.b   Invuln
    bne   EnemyNext
    move.w  #5*256,d0
    moveq   #39,d1
    bsr     HurtPlayer

EnemyNext:
    lea     E_SIZE(a4),a4
    addq.w  #1,d7
    cmpi.w  #N_ENEMY,d7
    bne     EnemyLoop
    rts

| a4 = enemy, d3 = sideways step: tried with the leading edge of the body.
| Z set when it moved.
EnemyTryX:
    move.l  E_X(a4),d5
    add.l   d3,d5
    move.l  d5,d0
    asr.l   #8,d0
    tst.l   d3
    bmi   1f
    addq.w  #6,d0
    bra   2f
1:  subq.w  #6,d0
2:  move.l  E_Y(a4),d1
    asr.l   #8,d1
    bsr     SolidAt
    bne   3f
    move.l  d5,E_X(a4)
    moveq   #0,d0
3:  rts

| a4 = enemy, d4 = step up or down: tried with both feet. Z set when it moved.
EnemyTryY:
    move.l  E_Y(a4),d5
    add.l   d4,d5
    move.l  d5,d1
    asr.l   #8,d1
    cmpi.w  #211,d1
    bgt   2f
    move.w  d1,d6
    move.l  E_X(a4),d0
    asr.l   #8,d0
    subq.w  #5,d0
    bsr     SolidAt
    bne   2f
    move.l  E_X(a4),d0
    asr.l   #8,d0
    addq.w  #5,d0
    move.w  d6,d1
    bsr     SolidAt
    bne   2f
    move.l  d5,E_Y(a4)
    moveq   #0,d0
2:  rts

| a4 = enemy, d2 = speed -> its velocity set towards the investigator; d3 = distance
AimEnemy:
    move.l  E_X(a4),d0
    asr.l   #8,d0
    move.l  E_Y(a4),d1
    asr.l   #8,d1
    move.l  PlayerX,d4
    asr.l   #8,d4
    move.l  PlayerY,d5
    asr.l   #8,d5
    bsr     Aim
    move.w  d0,E_VX(a4)
    move.w  d1,E_VY(a4)
    move.w  d0,d4                       | which of eight ways it faces: sideways when
    bpl   1f                            | x leads by two to one, up or down when y does
    neg.w   d4
1:  move.w  d1,d5
    bpl   2f
    neg.w   d5
2:  move.w  d5,d2
    add.w   d2,d2
    cmp.w   d2,d4
    bhi   5f
    move.w  d4,d2
    add.w   d2,d2
    cmp.w   d2,d5
    bhi   6f
    tst.w   d0
    bmi   3f
    moveq   #1,d2
    tst.w   d1
    bmi   7f
    moveq   #3,d2
    bra   7f
3:  moveq   #7,d2
    tst.w   d1
    bmi   7f
    moveq   #5,d2
    bra   7f
5:  moveq   #2,d2
    tst.w   d0
    bpl   7f
    moveq   #6,d2
    bra   7f
6:  moveq   #0,d2
    tst.w   d1
    bmi   7f
    moveq   #4,d2
7:  move.b  d2,E_FACE(a4)
    rts

CultistFire:
    lea     EShots,a1
    moveq   #N_ESHOT-1,d6
1:  tst.b   S_ON(a1)
    beq   2f
    lea     S_SIZE(a1),a1
    dbra    d6,1b
    rts
2:  move.l  E_X(a4),d0
    move.l  d0,S_X(a1)
    asr.l   #8,d0
    move.l  E_Y(a4),d1
    subi.l  #14<<8,d1
    move.l  d1,S_Y(a1)
    asr.l   #8,d1
    move.l  PlayerX,d4
    asr.l   #8,d4
    move.l  PlayerY,d5
    asr.l   #8,d5
    subi.w  #12,d5
    move.w  #SPD_ESHOT,d2
    bsr     Aim
    move.w  d0,S_VX(a1)
    move.w  d1,S_VY(a1)
    move.b  #220,S_LIFE(a1)
    move.b  #1,S_ON(a1)
    moveq   #0x22,d0
    bra     SndPut

| ------------------------------------------------------------------ hostile shots
EShotStep:
    lea     EShots,a1
    moveq   #N_ESHOT-1,d7
1:  tst.b   S_ON(a1)
    beq   4f
    subq.b  #1,S_LIFE(a1)
    beq   3f
    move.w  S_VX(a1),d0
    ext.l   d0
    add.l   d0,S_X(a1)
    move.w  S_VY(a1),d0
    ext.l   d0
    add.l   d0,S_Y(a1)
    move.l  S_X(a1),d2
    asr.l   #8,d2
    move.l  S_Y(a1),d3
    asr.l   #8,d3
    cmpi.w  #6,d2
    blt   3f
    cmpi.w  #313,d2
    bgt   3f
    cmpi.w  #28,d3
    blt   3f
    cmpi.w  #218,d3
    bgt   3f
    move.w  d2,d0
    move.w  d3,d1
    bsr     SolidAt
    bne   3f
    tst.b   Invuln                      | a dash carries the investigator through
    bne   4f
    move.l  PlayerX,d0
    asr.l   #8,d0
    sub.w   d2,d0
    addq.w  #6,d0
    cmpi.w  #12,d0
    bhi   4f
    move.l  PlayerY,d1
    asr.l   #8,d1
    subi.w  #12,d1
    sub.w   d3,d1
    addi.w  #9,d1
    cmpi.w  #18,d1
    bhi   4f
    move.w  #8*256,d0                   | 8 vitality (p.5)
    moveq   #24,d1
    bsr     HurtPlayer
3:  clr.b   S_ON(a1)
4:  lea     S_SIZE(a1),a1
    dbra    d7,1b
    rts

| ------------------------------------------------------------------ relics
PickStep:
    lea     Picks,a1
    moveq   #N_PICK-1,d7
1:  tst.b   P_TYPE(a1)
    beq   3f
    subq.w  #1,P_T(a1)
    beq   2f
    tst.b   P_HID(a1)                   | a hidden relic he cannot see cannot be taken
    beq   766f
    cmpi.b  #2,Band
    bcs   3f
766: move.l PlayerX,d0                  | within 12 px of the investigator (p.3)
    asr.l   #8,d0
    sub.w   P_X(a1),d0
    addi.w  #12,d0
    cmpi.w  #24,d0
    bhi   3f
    move.l  PlayerY,d1
    asr.l   #8,d1
    subq.w  #8,d1
    sub.w   P_Y(a1),d1
    addi.w  #12,d1
    cmpi.w  #24,d1
    bhi   3f
    bsr   Collect
    bne   3f
2:  clr.b   P_TYPE(a1)
3:  lea     P_SIZE(a1),a1
    dbra    d7,1b
    rts

| a1 = relic -> Z set when it was taken
Collect:
    moveq   #0,d0
    move.b  P_TYPE(a1),d0
    subq.w  #1,d0
    lsl.w   #2,d0
    movea.l CollectTab(pc,d0.w),a0
    jmp     (a0)
CollectTab:
    .long   TakeWard, TakeFlask, TakeSoul, TakeChalice, TakeWebley, TakeThompson, TakeShotgun
    .long   TakeProjector, TakeResonator, TakeFlame, TakeHand, TakeEye, TakeBook
    .long   TakeSym, TakeAmulet, TakeKey, TakeDream, TakeManu, TakeCandle, TakeHeart, TakeKnow, TakeRites, TakeLit
    .long   TakeFalse, TakeFalse, TakeFalse, TakeFalse

TakeWard:                               | Elder Sign: no sanity drain for 8 s (p.4)
    move.w  #480,WardT
    moveq   #1,d0
    move.w  #150,d1
    bsr     SetMsg
    moveq   #0x27,d0
    bra     Took
TakeFlask:                              | +20 sanity
    addi.w  #20*256,San
    cmpi.w  #MAXRES,San
    bls   1f
    move.w  #MAXRES,San
1:  moveq   #5,d0
    moveq   #90,d1
    bsr     SetMsg
    moveq   #0x24,d0
    bra     Took
TakeSoul:                               | +9 soul
    addi.w  #9*256,Soul
    cmpi.w  #MAXRES,Soul
    bls   1f
    move.w  #MAXRES,Soul
1:  tst.w   MsgT                        | say what it gave, unless a banner is up
    bne   800f
    moveq   #41,d0
    moveq   #90,d1
    bsr     SetMsg
800: moveq  #0x24,d0
    bra     Took
TakeChalice:                            | +18 vitality for 8 soul, or it stays
    cmpi.w  #8*256,Soul
    bcc   1f
    moveq   #2,d0
    moveq   #60,d1
    bsr     SetMsg
    moveq   #1,d0
    rts
1:  subi.w  #8*256,Soul
    addi.w  #18*256,Vit
    cmpi.w  #MAXRES,Vit
    bls   2f
    move.w  #MAXRES,Vit
2:  moveq   #40,d0
    move.w  #120,d1
    bsr     SetMsg
    moveq   #0x24,d0
    bra     Took
TakeWebley:
    clr.b   Weapon
    move.b  #1,WLevel
    moveq   #0x24,d0
    bra     Took
TakeHand:                               | a rite's relic: it is the rite on C from now on
    moveq   #1,d2
    moveq   #19,d3
    bra   9f
TakeEye:
    moveq   #2,d2
    moveq   #20,d3
    bra   9f
TakeBook:
    moveq   #3,d2
    moveq   #21,d3
9:  move.b  d2,Rite
    move.w  d3,d0
    move.w  #150,d1
    bsr     SetMsg
    moveq   #0x27,d0
    bra     Took
TakeProjector:
    moveq   #3,d2
    moveq   #16,d3
    bra   0f
TakeResonator:
    moveq   #4,d2
    moveq   #17,d3
    bra   0f
TakeFlame:
    moveq   #5,d2
    moveq   #18,d3
    bra   0f
TakeShotgun:
    moveq   #2,d2
    moveq   #13,d3
    bra   0f
TakeThompson:                           | a repeat raises the level, to 3 (p.5); the other
    moveq   #1,d2                       | gun starts again at 1
    moveq   #4,d3
TakeGun:
0:  cmp.b   Weapon,d2
    beq   1f
    move.b  d2,Weapon
    move.b  #1,WLevel
    bra   2f
1:  cmpi.b  #3,WLevel
    bcc   2f
    addq.b  #1,WLevel
2:  move.w  d3,d0
    moveq   #90,d1
    bsr     SetMsg
    moveq   #0x24,d0
Took:
    bsr     SndPut
    addq.w  #1,Relics
    addi.l  #25,Score                   | 25 a relic (p.6)
    moveq   #0,d0
    rts

| ------------------------------------------------------------------ spawn warnings
TeleStep:
    lea     Teles,a1
    moveq   #N_TELE-1,d7
1:  tst.b   P_TYPE(a1)
    beq   6f
    subq.w  #1,P_T(a1)
    bne   6f
    move.l  PlayerX,d0                  | never on top of the investigator (p.3)
    asr.l   #8,d0
    sub.w   P_X(a1),d0
    addi.w  #24,d0
    cmpi.w  #48,d0
    bhi   2f
    move.l  PlayerY,d1
    asr.l   #8,d1
    sub.w   P_Y(a1),d1
    addi.w  #24,d1
    cmpi.w  #48,d1
    bhi   2f
    move.w  #12,P_T(a1)
    bra   6f
2:  lea     Enemies,a4
    moveq   #N_ENEMY-1,d6
3:  tst.b   E_TYPE(a4)
    beq   4f
    lea     E_SIZE(a4),a4
    dbra    d6,3b
    bra   5f
4:  movea.l a4,a0
    moveq   #E_SIZE/4-1,d0
41: clr.l   (a0)+
    dbra    d0,41b
    move.b  P_TYPE(a1),E_TYPE(a4)
    moveq   #0,d0                       | met, for the bestiary and the tally
    move.b  P_TYPE(a1),d0
    lea     MetBit(pc),a0
    move.b  -1(a0,d0.w),d0
    bsr     Meet
    moveq   #0,d0
    move.w  P_X(a1),d0
    lsl.l   #8,d0
    move.l  d0,E_X(a4)
    moveq   #0,d0
    move.w  P_Y(a1),d0
    lsl.l   #8,d0
    move.l  d0,E_Y(a4)
    moveq   #0,d0                       | Deep One 24, cultist 18, Mi-Go 30, Shoggoth 90,
    move.b  E_TYPE(a4),d0               | Hunting Horror 45, Star-spawn 150 (p.5)
    add.w   d0,d0
    lea     HpTab(pc),a0
    move.w  -2(a0,d0.w),E_HP(a4)
    cmpi.b  #7,E_TYPE(a4)
    bne   5f
    moveq   #12,d0                      | an elite is announced
    move.w  #150,d1
    bsr     SetMsg
5:  clr.b   P_TYPE(a1)
6:  lea     P_SIZE(a1),a1
    dbra    d7,1b
    rts

HpTab:
    .word   240, 180, 300, 900, 200, 450, 1500, 1200   | a copy's is its time: 20 s

PartStep:
    lea     Parts,a1
    moveq   #N_PART-1,d7
1:  tst.b   P_TYPE(a1)
    beq   2f
    subq.w  #1,P_T(a1)
    bne   2f
    clr.b   P_TYPE(a1)
2:  lea     P_SIZE(a1),a1
    dbra    d7,1b
    rts

| ------------------------------------------------------------------ director
| 15 second blocks: spawn requests at 0, 5 and 10 s, a resource check at 7.5 s (p.6)
| The design's schedule (p.6: requests at 0, 5 and 10 s of each 15 s block) with a shape
| Leon asked for on 7 Dec 2026, since the table alone opens every chapter near its full
| pace. The request at 0 s is the wave, half the ceiling; those at 5 and 10 s only top
| up, a quarter of it. (A third and an eighth, tried first, starved the room: the plain
| bot lasted 518 s where it had lasted 189.) An emptied arena gets a second and a half of
| quiet and then a wave of its own. And the ceiling eases in over a chapter's first 30 s (SpawnRequest).
| Since his first goes the ceiling is also a share of the table, by chapter (CeilTab).
Director:
    tst.w   BreathT
    beq   0f
    subq.w  #1,BreathT
    bne   0f
    move.w  #1,WaveNow
    bsr     SpawnRequest
0:  addq.w  #1,DirT
    move.w  DirT,d0
    cmpi.w  #900,d0
    bcs   1f
    clr.w   DirT
    addq.w  #1,Block
    rts
1:  cmpi.w  #450,d0
    beq     ResourceCheck
    cmpi.w  #1,d0
    beq   3f
    cmpi.w  #300,d0
    beq   4f
    cmpi.w  #600,d0
    beq   4f
    andi.w  #31,d0
    bne   2f
    tst.w   BreathT
    bne   2f
    bsr     CountThreats
    tst.w   d6
    bne   2f
    move.w  #90,BreathT
2:  rts
3:  move.w  #1,WaveNow
    bra   SpawnRequest
4:  clr.w   WaveNow
    bra   SpawnRequest

SpawnRequest:
    bsr     CountThreats
    moveq   #0,d5                       | how many may be alive (p.6):
    move.w  Seconds,d5                  | minute 0: 6 rising to 12
    cmpi.w  #60,d5
    bcc   1f
    divu    #10,d5
    addq.w  #6,d5
    bra   3f
1:  cmpi.w  #240,d5                     | minutes 1 to 4: 12 rising to 24
    bcc   2f
    subi.w  #60,d5
    divu    #15,d5
    addi.w  #12,d5
    bra   3f
2:  cmpi.w  #480,d5
    bcc   21f
    subi.w  #240,d5                     | chapter 2: 18 rising to 32
    divu    #17,d5
    addi.w  #18,d5
    bra   3f
21: cmpi.w  #720,d5
    bcc   22f
    subi.w  #480,d5                     | chapter 3: 22 rising to 36
    divu    #17,d5
    addi.w  #22,d5
    bra   3f
22: cmpi.w  #960,d5
    bcc   23f
    subi.w  #720,d5                     | chapter 4: 26 rising to 40
    divu    #17,d5
    addi.w  #26,d5
    bra   3f
23: subi.w  #960,d5                     | chapter 5: 32 rising to 48, every slot there is
    divu    #11,d5
    addi.w  #32,d5
    cmpi.w  #48,d5
    bls   3f
    moveq   #48,d5
3:  moveq   #0,d0                       | Leon found the table's pace too hard: a share of it,
    move.b  Chapter,d0                  | in eighths by chapter
    lea     CeilTab(pc),a0
    move.b  (a0,d0.w),d0
    mulu    d0,d5
    lsr.l   #3,d5
    moveq   #0,d0                       | the first 30 s of a chapter: a third of the table's
    move.w  Seconds,d0                  | figure, rising to all of it
    divu    #240,d0
    swap    d0
    cmpi.w  #30,d0
    bcc   752f
    addi.w  #15,d0
    mulu    d0,d5
    divu    #45,d5
752: moveq  #0,d4                       | a wave is half the ceiling and never fewer than
    move.w  d5,d4                       | two; a top-up a quarter, never fewer than one
    lsr.w   #1,d4
    tst.w   WaveNow
    beq   753f
    cmpi.w  #2,d4
    bcc   754f
    moveq   #2,d4
    bra   754f
753: lsr.w  #1,d4
    bne   754f
    moveq   #1,d4
754: subq.w #1,d4
4:  cmp.w   d5,d6
    bcc   7f
    moveq   #1,d3                       | Deep One, 1 credit
    move.w  #256,d2
    cmpi.w  #60,Seconds                 | cultists from the first minute on, 2 credits
    bcs   5f
    lea     RngDir,a0
    bsr     Rng
    andi.w  #3,d0
    bne   45f
    moveq   #2,d3
    move.w  #512,d2
    moveq   #2,d0                       | ten cultists is a firing line: past that, a Deep One
    bsr     CountType
    cmpi.w  #10,d1
    bcs   5f
    bra   47f
45: cmpi.w  #1,d0                       | the Mi-Go joins in the second chapter: fast, 2 credits
    bne   46f
    tst.b   Chapter
    beq   5f
    moveq   #3,d3
    move.w  #512,d2
    bra   5f
46: cmpi.w  #2,d0                       | the Shoggoth in the third: heavy, 4 credits, three at most
    bne   48f
    cmpi.b  #2,Chapter
    bcs   5f
    lea     RngDir,a0                   | one of these rolls in four asks for the Star-spawn
    bsr     Rng                         | instead: elite, 8 credits, never two at once
    andi.w  #3,d0
    bne   461f
    tst.w   MsgT                        | not while a banner is up: it has its own
    bne   461f
    cmpi.w  #1180,Seconds               | and no new elite in the last twenty seconds (p.6)
    bcc   461f
    moveq   #7,d0
    bsr     CountType
    tst.w   d1
    bne   461f
    moveq   #7,d3
    move.w  #2048,d2
    bra   5f
48: cmpi.b  #3,Chapter                  | the Hunting Horror in the fourth: fast, 2 credits,
    bcs   5f                            | six at most
    moveq   #6,d0
    bsr     CountType
    cmpi.w  #HORR_MAX,d1
    bcc   5f
    moveq   #6,d3
    move.w  #512,d2
    bra   5f
461: moveq  #4,d0
    bsr     CountType
    cmpi.w  #SHOG_MAX,d1
    bcc   5f
    moveq   #4,d3
    move.w  #1024,d2
    bra   5f
47: moveq   #1,d3
    move.w  #256,d2
5:  cmp.w   Credit,d2
    bhi   7f
    lea     RngDir,a0
    moveq   #72,d1
    bsr     PickSpot
    bne   7f
    cmpi.w  #7,d3                       | 64 px of Star-spawn does not fit under the top wall
    bne   55f
    cmpi.w  #104,d1
    bcs   7f
55:
    lea     Teles,a1
    moveq   #N_TELE-1,d7
6:  tst.b   P_TYPE(a1)
    beq   8f
    lea     P_SIZE(a1),a1
    dbra    d7,6b
7:  rts
8:  move.b  d3,P_TYPE(a1)
    clr.w   P_DRAWN(a1)
    move.w  #30,P_T(a1)                 | half a second of warning (p.3 asks 350 ms)
    move.w  d0,P_X(a1)
    move.w  d1,P_Y(a1)
    sub.w   d2,Credit
    addq.w  #1,d6
    dbra    d4,4b
    rts

CeilTab:                                | how many may be alive, in eighths of p.6's table: half in
    .byte   4, 3, CEIL3, CEIL4, CEIL5   | the first chapter, three eighths in the second, a quarter
                                        | from the third (see BUILD_NOTES)
    .even

| d0 = type -> d1 = how many are alive or on their way. Keeps d2-d7.
CountType:
    move.l  d2,-(sp)
    lea     Enemies,a0
    moveq   #0,d1
    moveq   #N_ENEMY-1,d2
1:  cmp.b   E_TYPE(a0),d0
    bne   2f
    addq.w  #1,d1
2:  lea     E_SIZE(a0),a0
    dbra    d2,1b
    lea     Teles,a0                    | and those whose marks are still drawing
    moveq   #N_TELE-1,d2
3:  cmp.b   P_TYPE(a0),d0
    bne   4f
    addq.w  #1,d1
4:  lea     P_SIZE(a0),a0
    dbra    d2,3b
    move.l  (sp)+,d2
    rts

| -> d6 = enemies alive plus warnings pending
CountThreats:
    moveq   #0,d6
    lea     Enemies,a0
    moveq   #N_ENEMY-1,d0
1:  tst.b   E_TYPE(a0)
    beq   2f
    addq.w  #1,d6
2:  lea     E_SIZE(a0),a0
    dbra    d0,1b
    lea     Teles,a0
    moveq   #N_TELE-1,d0
3:  tst.b   P_TYPE(a0)
    beq   4f
    addq.w  #1,d6
4:  lea     P_SIZE(a0),a0
    dbra    d0,3b
    rts

| a0 = stream, d1 = least distance from the investigator -> d0,d1 = a free spot
| (feet), Z set; Z clear when twelve tries found none. Keeps d2-d7.
PickSpot:
    movem.l d2-d7/a1,-(sp)
    movea.l a0,a1
    move.w  d1,d7
    moveq   #11,d6
1:  movea.l a1,a0
    move.w  #280,d3
    bsr     RandN
    addi.w  #20,d0
    move.w  d0,d4
    movea.l a1,a0
    move.w  #144,d3
    bsr     RandN
    addi.w  #58,d0
    move.w  d0,d5
    move.w  d4,d0
    move.w  d5,d1
    bsr     SolidAt
    bne   5f
    move.w  d4,d0
    move.w  d5,d1
    subi.w  #10,d1
    bsr     SolidAt
    bne   5f
    move.w  d4,d0
    subq.w  #8,d0
    move.w  d5,d1
    bsr     SolidAt
    bne   5f
    move.w  d4,d0
    addq.w  #8,d0
    move.w  d5,d1
    bsr     SolidAt
    bne   5f
    move.l  PlayerX,d0
    asr.l   #8,d0
    sub.w   d4,d0
    bpl   2f
    neg.w   d0
2:  move.l  PlayerY,d1
    asr.l   #8,d1
    sub.w   d5,d1
    bpl   3f
    neg.w   d1
3:  cmp.w   d0,d1
    bls   4f
    move.w  d1,d0
4:  cmp.w   d7,d0
    bcs   5f
    move.w  d4,d0
    move.w  d5,d1
    movem.l (sp)+,d2-d7/a1
    cmp.w   d0,d0
    rts
5:  dbra    d6,1b
    movem.l (sp)+,d2-d7/a1
    moveq   #1,d0
    rts

| The resource check, every 15 s. Guarantees from p.4: a soul fragment at least
| every 18 s, a clarity flask every 45 s. The starter ward and clarity come with
| the first check (p.6). The rest is my pacing for the slice: an Elder Sign every
| 75 s, a blood chalice when vitality is under half, a Thompson at 0:37 and then
| each minute until level 3.
ResourceCheck:
    btst    #0,Block+1                  | a hidden relic every other check, a soul fragment
    beq   765f                          | and the Yellow Manuscript in turn. It lies 20 s and
    moveq   #3,d3                       | can be seen and taken only while sanity is under 60
    btst    #0,HDrop                    | (p.4: "reveal hidden relics" from the 40 to 59 band;
    beq   769f                          | which relics, how often and how long are mine)
    moveq   #18,d3
769: addq.b #1,HDrop
    st      HideF
    bsr     DropPick
    clr.b   HideF
765: moveq  #3,d3
    bsr     DropPick
    cmpi.w  #SOUL_PITY,Soul             | nearly out of soul: one more, since without it there
    bcc   799f                          | is no chalice, no trade for sanity and no rite
    moveq   #3,d3
    bsr     DropPick
799: addq.b #1,FlaskCnt
    tst.w   Block
    beq   1f
    cmpi.b  #3,FlaskCnt
    bcs   2f
1:  clr.b   FlaskCnt
    moveq   #2,d3
    bsr     DropPick
2:  addq.b  #1,WardCnt
    tst.w   Block
    beq   3f
    cmpi.b  #5,WardCnt
    bcs   4f
3:  clr.b   WardCnt
    moveq   #1,d3
    bsr     DropPick
4:  addq.b  #1,ChalCnt
    cmpi.w  #CHAL_UNDER,Vit
    bcc   5f
    cmpi.b  #CHAL_EVERY,ChalCnt
    bcs   5f
    clr.b   ChalCnt
    moveq   #4,d3
    bsr     DropPick
    tst.w   MsgT                        | say so, unless a banner is already up
    bne   5f
    moveq   #39,d0
    move.w  #150,d1
    bsr     SetMsg
5:  move.w  Block,d0
    subq.w  #2,d0
    bmi   7f
    andi.w  #3,d0
    bne   7f
    moveq   #0,d0                       | the long guns turn about: Thompson and shotgun at
    move.b  Chapter,d0                  | first, then one more each chapter: Projector,
    addq.w  #2,d0                       | Resonator, Black Flame (mine)
    cmpi.w  #5,d0
    bls   6f
    moveq   #5,d0
6:  moveq   #0,d3
    move.b  WDrop,d3
    addq.b  #1,WDrop
    divu    d0,d3
    swap    d3
    addq.w  #6,d3
    bsr     DropPick
7:  move.w  Block,d0                    | a rite's relic at 3:07 and every two minutes after:
    subi.w  #12,d0                      | Hand, Eye, Necronomicon, round again (mine)
    bmi   8f
    andi.w  #7,d0
    bne   8f
    moveq   #0,d3
    move.b  RDrop,d3
    addq.b  #1,RDrop
    divu    #3,d3
    swap    d3
    addi.w  #11,d3
    bsr     DropPick
8:  moveq   #0,d0                       | the lesser relics in turn, one each 45 s from 1:07:
    move.w  Block,d0                    | Amulet, Silver Key, Dreamstone, Yellow Manuscript,
    subq.w  #4,d0                       | Black Candle, Heart, forbidden knowledge (mine)
    bmi   9f
    divu    #3,d0
    swap    d0
    tst.w   d0
    bne   81f
    moveq   #0,d3
    move.b  XDrop,d3
    addq.b  #1,XDrop
    divu    #7,d3
    swap    d3
    addi.w  #15,d3
    bsr     DropPick
81: move.w  Block,d0                    | Last Rites at 5:07 and each four minutes after,
    subi.w  #20,d0                      | while he carries none (mine)
    bmi   82f
    andi.w  #15,d0
    bne   82f
    tst.b   LastR
    bne   82f
    moveq   #22,d3
    bsr     DropPick
82: cmpi.w  #36,Block                   | the Symbiote at 9:07 and 14:07 (mine)
    beq   83f
    cmpi.w  #56,Block
    bne   9f
83: moveq   #14,d3
    bsr     DropPick
9:  cmpi.b  #1,Chapter                  | Miskatonic: a false relic with every check, in turn
    bne   732f                          | Elder Sign, flask, soul fragment, chalice (p.6: "false
    moveq   #3,d3                       | relics with broken outline"; the pace is mine)
    and.b   FDrop,d3
    addq.b  #1,FDrop
    addi.w  #24,d3
    bsr     DropPick
732: rts

| d3 = relic kind. Placed by the drop stream, clear of walls, the investigator
| and hostile shots (p.4); it lies for 12 s.
DropPick:
    moveq   #2,d5
1:  lea     RngDrop,a0
    moveq   #28,d1
    bsr     PickSpot
    bne   6f
    lea     EShots,a1
    moveq   #N_ESHOT-1,d7
2:  tst.b   S_ON(a1)
    beq   3f
    move.l  S_X(a1),d2
    asr.l   #8,d2
    sub.w   d0,d2
    addi.w  #12,d2
    cmpi.w  #24,d2
    bhi   3f
    move.l  S_Y(a1),d2
    asr.l   #8,d2
    sub.w   d1,d2
    addi.w  #12,d2
    cmpi.w  #24,d2
    bhi   3f
    dbra    d5,1b                       | too near a shot: look again
    rts
3:  lea     S_SIZE(a1),a1
    dbra    d7,2b
    lea     Picks,a1
    moveq   #N_PICK-1,d7
4:  tst.b   P_TYPE(a1)
    beq   5f
    lea     P_SIZE(a1),a1
    dbra    d7,4b
    rts
5:  move.b  d3,P_TYPE(a1)
    move.w  #720,P_T(a1)
    move.b  HideF,P_HID(a1)
    beq   770f
    move.w  #1200,P_T(a1)
    cmpi.b  #2,Band
    bcs   770f
    movem.l d0-d1,-(sp)
    moveq   #38,d0
    move.w  #120,d1
    bsr     SetMsg
    movem.l (sp)+,d0-d1
770:
    move.w  d0,P_X(a1)
    subq.w  #8,d1
    move.w  d1,P_Y(a1)
    clr.w   P_DRAWN(a1)
6:  rts

| ------------------------------------------------------------------ rules
| The Mi-Go's rings open; fully open, they cost 6 sanity to anyone inside (p.5).
MRingStep:
    lea     MRings,a1
    moveq   #N_MRING-1,d7
1:  tst.b   R_T(a1)
    beq   3f
    subq.b  #1,R_T(a1)
    bne   3f
    move.l  PlayerX,d0
    asr.l   #8,d0
    sub.w   R_X(a1),d0
    muls    d0,d0
    move.l  PlayerY,d1
    asr.l   #8,d1
    subi.w  #12,d1
    sub.w   R_Y(a1),d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #40*40,d0
    bcc   3f
    tst.b   Invuln                      | a dash carries him through it
    bne   3f
    move.w  #6*256,d0
    bsr     PsyHit
    beq   3f
2:  move.b  #20,Invuln
    moveq   #9,d0
    move.w  #90,d1
    bsr     SetMsg
    moveq   #0x26,d0
    bsr     SndPut
3:  addq.l  #R_SIZE,a1
    dbra    d7,1b
    rts

| 4:00, 8:00 and 12:00. The place gives way to the next: new picture, new walls, the old
| horrors gone, two seconds to look round (p.6).
| From one chapter to the next (p.6: "At chapter transition use 2 s overlay/fade while
| retaining player state"; Leon, 7 Dec 2026: "jsut a flip. need some fade out, stage 2,
| fade in"). The room goes dark over CHAP_OUT steps, three steps a level (the arena's
| palettes on the first, half the game's on each of the next two), a card names the stage
| on black for CHAP_CARD steps, ChapterInit runs unseen and the new room comes up the
| same way. The clock and everything in the room stand still for it, as for Azathoth's
| vision. The lengths and the card are mine.
    .equ CHAP_OUT,  24
    .equ CHAP_CARD, 80
    .equ CHAP_T,    CHAP_OUT+CHAP_CARD+1+24
ChapStart:
    move.w  #CHAP_T,ChapT
    moveq   #0x13,d0                    | the music drops under it
    bra     SndPut
ChapStep:
    moveq   #0,d0
    move.w  #CHAP_T,d0
    sub.w   ChapT,d0                    | d0 = steps since it began
    subq.w  #1,ChapT
    cmpi.w  #CHAP_OUT,d0
    bcc   793f
    divu    #3,d0                       | going dark: 1 to 8 eighths off
    move.w  d0,d1
    addq.w  #1,d1
    bra   796f
793: bne   794f
    lea     TxtStage,a0                 | black: the card
    moveq   #16,d0
    moveq   #12,d1
    move.w  #0x1000,d2
    bsr     Print
    move.w  #FIXMAP+22*32+12,(a5)       | the number after it, column 22: chapter 0 is
    moveq   #0,d0                       | stage 1, so the one coming is this plus two
    move.b  Chapter,d0
    addi.w  #0x1032,d0
    move.w  d0,2(a5)
    moveq   #0,d0
    move.b  Chapter,d0
    lsl.w   #3,d0
    lea     StageTab(pc),a1
    adda.w  d0,a1
    move.w  (a1)+,d0
    addq.l  #2,a1
    movea.l (a1),a0
    moveq   #15,d1
    moveq   #0,d2
    bra     Print
794: cmpi.w #CHAP_OUT+CHAP_CARD,d0
    bcs   798f
    bne   795f
    lea     TxtStageNo,a0               | the card goes, the next chapter is set up in the dark
    moveq   #9,d0
    moveq   #12,d1
    moveq   #0,d2
    bsr     Print
    lea     TxtStageNo,a0
    moveq   #9,d0
    moveq   #15,d1
    moveq   #0,d2
    bsr     Print
    bsr     ChapterInit
    moveq   #0x14,d0                    | and its music comes up with the room
    bra     SndPut
795: subi.w #CHAP_OUT+CHAP_CARD+1,d0    | coming up: 7 to 0 eighths off
    divu    #3,d0
    moveq   #7,d1
    sub.w   d0,d1
796: swap   d0                          | d0 = which of the level's three steps, d1 = eighths off
    tst.w   d0
    bne   797f
    move.b  d1,FadeDark
    move.b  PalMode,d0
    addq.b  #1,d0
    move.b  d0,PalReq
    rts
797: bset   d0,FadeReq
798: rts
StageTab:                               | the card's second line by the chapter being left: column, text
    .word   9, 0
    .long   TxtStage1
    .word   10, 0
    .long   TxtStage2
    .word   13, 0
    .long   TxtStage3
    .word   17, 0
    .long   TxtStage4

ChapterInit:
    addq.b  #1,Chapter
    moveq   #0x15,d0                    | the chapter's own arrangement, from its first bar
    add.b   Chapter,d0
    bsr     SndPut
    move.b  Chapter,Arena
    clr.w   MaskT
    st      ArenaReq
    move.w  #SPR_MRING*64,d0            | the tide borrowed the first ring's sprites
    move.w  #PAL_MRING<<8,d4
    bsr     RingTiles
    clr.w   TideT
    clr.w   TideX
    clr.b   Sym+S_ON
    lea     Grows,a0
    moveq   #N_GROW*G_SIZE/2-1,d0
701: clr.w  (a0)+
    dbra    d0,701b
    moveq   #0,d0
    move.b  Chapter,d0
    lsl.w   #2,d0
    lea     ChapSolid,a0
    move.l  (a0,d0.w),SolidPtr
    lea     MRings,a0
    move.w  #(N_MRING*R_SIZE+N_ENEMY*E_SIZE+N_PSHOT*S_SIZE+N_ESHOT*S_SIZE)/2-1,d0
1:  clr.w   (a0)+
    dbra    d0,1b
    lea     Teles,a0
    moveq   #N_TELE*P_SIZE/2-1,d0
2:  clr.w   (a0)+
    dbra    d0,2b
    lea     Tents,a0                    | and the lane and storm clocks after them
    moveq   #(N_TENT*TN_SIZE+10)/2-1,d0
21: clr.w   (a0)+
    dbra    d0,21b
    clr.b   GateIn
    lea     Picks,a1                    | a relic that would lie inside the furniture goes too
    moveq   #N_PICK-1,d7
3:  tst.b   P_TYPE(a1)
    beq   4f
    move.w  P_X(a1),d0
    move.w  P_Y(a1),d1
    bsr     BoxFree
    beq   4f
    clr.b   P_TYPE(a1)
4:  lea     P_SIZE(a1),a1
    dbra    d7,3b
    move.l  PlayerX,d0
    asr.l   #8,d0
    move.l  PlayerY,d1
    asr.l   #8,d1
    bsr     BoxFree
    beq   5f
    move.l  #160<<8,PlayerX             | the investigator stands clear, on the seal
    move.l  #150<<8,PlayerY
5:  move.b  #120,Invuln
    move.w  #780,DirT
    moveq   #0,d0
    move.b  Chapter,d0
    move.b  ChapMsg(pc,d0.w),d0
    move.w  #180,d1
    bsr     SetMsg
    moveq   #0x28,d0
    bra     SndPut

ChapMsg:
    .byte   0, 8, 10, 11, 14
    .even

| The Star-spawn's tentacles: shown from 40 steps down, eight pictures of five
| steps; up and lashing in pictures 3 to 5, when they cost 18 vitality (p.5).
TentStep:
    lea     Tents,a1
    moveq   #N_TENT-1,d7
1:  move.w  TN_T(a1),d0
    beq   3f
    subq.w  #1,TN_T(a1)
    cmpi.w  #11,d0
    bcs   3f
    cmpi.w  #25,d0
    bhi   3f
    move.l  PlayerX,d1
    asr.l   #8,d1
    sub.w   TN_X(a1),d1
    addi.w  #15,d1
    cmpi.w  #30,d1
    bhi   3f
    move.l  PlayerY,d1
    asr.l   #8,d1
    sub.w   TN_Y(a1),d1
    addi.w  #9,d1
    cmpi.w  #18,d1
    bhi   3f
    tst.b   Invuln
    bne   3f
    move.w  #TENT_DMG*256,d0
    moveq   #39,d1
    bsr     HurtPlayer
3:  addq.l  #TN_SIZE,a1
    dbra    d7,1b
    rts

| R'lyeh (p.3, p.6: tentacle lanes and psychic storms). Every ten seconds the
| channel nearest the investigator fills with eight tentacles from wall to wall,
| marked for a second first. Every seven a bolt is marked where he stands and
| falls there three quarters of a second later: 12 sanity inside 16 px.
LaneY:
    .word   106, 143, 190
RlyehStep:
    cmpi.b  #4,Chapter
    bne   9f
    addq.w  #1,LaneT
    cmpi.w  #600,LaneT
    bcs   4f
    lea     Tents,a1
    moveq   #N_TENT-1,d3
1:  tst.w   TN_T(a1)                    | a Star-spawn's line is still up: wait for it
    bne   4f
    addq.l  #TN_SIZE,a1
    dbra    d3,1b
    clr.w   LaneT
    move.l  PlayerY,d1
    asr.l   #8,d1
    move.w  LaneY(pc),d2                | the nearest of the three
    cmpi.w  #125,d1
    bcs   2f
    move.w  LaneY+2(pc),d2
    cmpi.w  #167,d1
    bcs   2f
    move.w  LaneY+4(pc),d2
2:  lea     Tents,a1
    moveq   #N_TENT-1,d3
    moveq   #36,d0
    moveq   #100,d1
3:  move.w  d1,TN_T(a1)
    move.w  d0,TN_X(a1)
    move.w  d2,TN_Y(a1)
    btst    #0,d3
    sne     TN_FLIP(a1)
    addi.w  #34,d0
    addq.w  #4,d1
    addq.l  #TN_SIZE,a1
    dbra    d3,3b
    moveq   #0x28,d0
    bsr     SndPut
4:  tst.w   StormT
    bne   5f
    addq.w  #1,StormW
    cmpi.w  #420,StormW
    bcs   9f
    clr.w   StormW
    move.w  #53,StormT
    move.l  PlayerX,d0
    asr.l   #8,d0
    move.w  d0,StormX
    move.l  PlayerY,d0
    asr.l   #8,d0
    move.w  d0,StormY
    rts
5:  subq.w  #1,StormT
    cmpi.w  #8,StormT
    bne   9f
    moveq   #0x29,d0
    bsr     SndPut
    move.l  PlayerX,d0
    asr.l   #8,d0
    sub.w   StormX,d0
    muls    d0,d0
    move.l  PlayerY,d1
    asr.l   #8,d1
    sub.w   StormY,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #16*16,d0
    bcc   9f
    tst.b   Invuln                      | a dash carries him out from under it
    bne   9f
    move.w  #12*256,d0
    bsr     PsyHit
    beq   9f
6:  move.b  #20,Invuln
    moveq   #0x26,d0
    bra     SndPut
9:  rts

| The Dreamlands' four gates, flat in the floor (p.3, p.6: paired gates, no blind
| teleports). Walking into one puts the investigator on its twin of the same
| colour; it will not take him back until he has stepped out. Each entry is the
| gate's centre, then its twin's.
GateTab:
    .word   69, 75, 250, 174,  250, 174, 69, 75         | teal
    .word   250, 75, 69, 174,  69, 174, 250, 75         | amber
GateStep:
    cmpi.b  #3,Chapter
    bne   9f
    move.l  PlayerX,d0
    asr.l   #8,d0
    move.l  PlayerY,d1
    asr.l   #8,d1
    lea     GateTab(pc),a0
    moveq   #3,d4
1:  move.w  d0,d3
    sub.w   (a0),d3
    addi.w  #9,d3
    cmpi.w  #18,d3
    bhi   2f
    move.w  d1,d3
    sub.w   2(a0),d3
    addq.w  #7,d3
    cmpi.w  #14,d3
    bls   3f
2:  addq.l  #8,a0
    dbra    d4,1b
    clr.b   GateIn
9:  rts
3:  tst.b   GateIn
    bne   9b
    st      GateIn
    move.w  d0,d2                       | a gate taken: Yog-Sothoth's page
    moveq   #10,d0
    bsr     Meet
    move.w  d2,d0                       | a spark where he was and where he is
    move.w  d1,d3
    subi.w  #12,d3
    moveq   #1,d0
    bsr     AddPart
    moveq   #0,d2
    move.w  4(a0),d2
    moveq   #0,d3
    move.w  6(a0),d3
    move.l  d2,d0
    lsl.l   #8,d0
    move.l  d0,PlayerX
    move.l  d3,d0
    lsl.l   #8,d0
    move.l  d0,PlayerY
    subi.w  #12,d3
    moveq   #1,d0
    bsr     AddPart
    cmpi.b  #24,Invuln                  | a moment to see where he has come out
    bcc   4f
    move.b  #24,Invuln
4:  cmpi.w  #25*256,San                 | a gate taken with sanity under 25: for two seconds
    bcc   757f                          | he sees the court of Azathoth, very far away (the
    move.w  #120,VisT                   | pitch: "a distant optional vision"; how it is
    move.b  #6,Arena                    | reached, and what it costs, are mine). The picture
    st      ArenaReq                    | takes the floor's place, Flush hides the rest
    moveq   #37,d0
    move.w  #60,d1
    bsr     SetMsg
    moveq   #8,d0
    bsr     Meet
    tst.w   VisSeen                     | the first time in a run it costs 5 sanity, and
    bne   758f                          | never the last of it
    move.w  #1,VisSeen
    cmpi.w  #6*256,San
    bcs   762f
    subi.w  #5*256,San
    bra   758f
762: move.w #256,San
758: moveq  #0x29,d0
    bra     SndPut
757: moveq  #0x28,d0
    bra     SndPut

| d0 = which of the twelve was met (0..7 the bestiary's first pages, 8 Azathoth, 9 Dagon,
| 10 Yog-Sothoth, 11 Shub-Niggurath): in this run, and since power on. Keeps every register.
Meet:
    move.l  d1,-(sp)
    move.w  RunMet,d1
    bset    d0,d1
    move.w  d1,RunMet
    move.w  Met,d1
    bset    d0,d1
    move.w  d1,Met
    move.l  (sp)+,d1
    rts
MetBit:     .byte   0, 1, 2, 3, 3, 4, 5, 6      | the bestiary's page by enemy type, 1 to 8

DrainTab:                               | sanity lost a second by chapter: 0.12, 0.18,
    .word   131, 197, 273, 371, 502     | 0.25, 0.34, 0.46 (p.4), in 1/65536 a step
MultTab:                                | score multiplier by sanity band (p.4), x 20
    .byte   20, 22, 25, 30, 40
BandPal:
    .byte   0, 1, 1, 2, 2
    .even

Rules:
    addq.w  #1,SubSec
    cmpi.w  #60,SubSec
    bcs   2f
    clr.w   SubSec
    addq.w  #1,Seconds
    addi.l  #10,Score                   | 10 a second survived (p.6)
    cmpi.w  #240,Seconds                | 4:00, 8:00, 12:00 and 16:00: the next chapter (p.3)
    beq   10f
    cmpi.w  #480,Seconds
    beq   10f
    cmpi.w  #720,Seconds
    beq   10f
    cmpi.w  #960,Seconds
    beq   10f
    cmpi.w  #1180,Seconds               | 19:40: the stars align (p.6)
    bne   11f
    moveq   #15,d0
    move.w  #240,d1
    bsr     SetMsg
    bra   11f
10: bsr     ChapStart
11:
    moveq   #0,d0                       | spawn credit: 1.5 a second rising to 4.0
    move.w  Seconds,d0                  | at 20:00, never more than 16 held (p.6)
    lsl.l   #3,d0
    divu    #15,d0
    addi.w  #384,d0
    add.w   Credit,d0
    cmpi.w  #4096,d0
    bls   1f
    move.w  #4096,d0
1:  move.w  d0,Credit
2:
    tst.w   WardT                       | a ward stops the drain (p.4)
    beq   3f
    subq.w  #1,WardT
    bra   5f
3:  tst.b   Sanct                       | nor is there any in a sanctuary
    bne   5f
    moveq   #0,d0
    move.w  Seconds,d0
    divu    #240,d0
    cmpi.w  #4,d0
    bls   4f
    moveq   #4,d0
4:  add.w   d0,d0
    lea     DrainTab(pc),a0
    move.w  (a0,d0.w),d0
    tst.w   ManuT                       | the Yellow Manuscript doubles it (p.4)
    beq   702f
    add.w   d0,d0
702: add.w  DrainAcc,d0
    move.w  d0,d1
    andi.w  #0xFF,d1
    move.w  d1,DrainAcc
    lsr.w   #8,d0
    sub.w   d0,San
    bpl   5f
    clr.w   San
5:
    move.w  San,d0                      | the music's harder take under 40 and the normal one
    tst.b   LowMus                      | again over 45, so it does not flutter (the recordings'
    bne   777f                          | own note asks for both figures)
    cmpi.w  #40*256,d0
    bcc   778f
    st      LowMus
    moveq   #0x1A,d0
    bsr     SndPut
    bra   778f
777: cmpi.w #45*256,d0
    bls   778f
    clr.b   LowMus
    moveq   #0x1B,d0
    bsr     SndPut
778:
    cmpi.w  #20*256,Soul                | soul under 20: say where more comes from, once until
    bcc   801f                          | it has been back over 30 (mine)
    tst.b   SoulLow
    bne   802f
    st      SoulLow
    tst.w   MsgT
    bne   802f
    moveq   #42,d0
    move.w  #150,d1
    bsr     SetMsg
    bra   802f
801: cmpi.w #30*256,Soul
    bcs   802f
    sf      SoulLow
802:
    move.w  San,d0                      | which band (p.4)
    moveq   #0,d1
    cmpi.w  #80*256,d0
    bcc   6f
    moveq   #1,d1
    cmpi.w  #60*256,d0
    bcc   6f
    moveq   #2,d1
    cmpi.w  #40*256,d0
    bcc   6f
    moveq   #3,d1
    cmpi.w  #20*256,d0
    bcc   6f
    moveq   #4,d1
6:  cmp.b   Band,d1
    beq   9f
    bls   7f
    movem.l d1,-(sp)                    | sinking: say so
    moveq   #3,d0
    move.w  #150,d1
    bsr     SetMsg
    moveq   #0x26,d0
    bsr     SndPut
    movem.l (sp)+,d1
7:  move.b  d1,Band
    lea     MultTab(pc),a0
    moveq   #0,d0
    move.b  (a0,d1.w),d0
    move.w  d0,Mult
    move.b  BandPal-MultTab(a0,d1.w),d0
    cmp.b   PalMode,d0
    beq   9f
    addq.b  #1,d0
    move.b  d0,PalReq
9:
    tst.w   MsgT
    beq   10f
    subq.w  #1,MsgT
    bne   10f
    clr.b   MsgId
10: cmpi.w  #1200,Seconds               | the deadline comes before the damage of the same step
    bcc   774f                          | (p.7): a hit that would kill on the step of 20:00 does not
    tst.w   Vit
    bne   703f
    lea     Vit,a0
    bsr     LastRites
    beq     DefeatInit
703: tst.w  San
    bne   704f
    lea     San,a0
    bsr     LastRites
    beq     DefeatInit
704:
    cmpi.w  #1200,Seconds               | 20:00: everything stops, he looks up, and a second
    bcs   12f                           | and a half later the Dreamer rises (p.6, p.11)
774: tst.w  Vit                         | a meter emptied on this very step is left its last point
    bne   775f
    move.w  #256,Vit
775: tst.w  San
    bne   776f
    move.w  #256,San
776: move.b #90,EndT
    clr.b   FlameT
    clr.b   FireFlash
    moveq   #0x13,d0                    | the music drops away
    bsr     SndPut
    moveq   #0x26,d0
    bra     SndPut
12: rts

| ------------------------------------------------------------------ the ninth set
| Weapon damage in d0, doubled while the Yellow Manuscript is read (p.4).
WDmg:
    tst.w   ManuT
    beq   1f
    add.w   d0,d0
1:  rts
| Occult damage in d0.w, raised as sanity falls (p.4: x1.00, 1.10, 1.25, 1.50, 1.80 by
| band). The occult things are the Elder Sign Projector, the Resonator, the Black Flame,
| the Symbiote and every rite; that reading of "occult" is mine. Keeps every register.
OccDmg:
    move.l  d1,-(sp)
    moveq   #0,d1
    move.b  Band,d1
    move.b  OccTab(pc,d1.w),d1
    mulu    d1,d0
    divu    #20,d0
    andi.l  #0xFFFF,d0
    move.l  (sp)+,d1
    rts
OccTab:
    .byte   20, 22, 25, 30, 36
    .even

| d0 = sanity to take (8.8): a hit on the mind. The Amulet of Mnar takes the
| next one (p.4). Z set when nothing landed. Keeps every register but d0.
PsyHit:
    tst.b   Safe
    bne   2f
    tst.w   AmuT
    beq   1f
    clr.w   AmuT
    move.l  d1,-(sp)
    moveq   #24,d0
    move.w  #120,d1
    bsr     SetMsg
    move.l  (sp)+,d1
    moveq   #0x27,d0
    bsr     SndPut
2:  moveq   #0,d0
    rts
1:  sub.w   d0,San
    bcc   3f
    clr.w   San
3:  moveq   #1,d0
    rts

| Last Rites, once: a meter that reached zero goes to 15 for 30 soul (p.4:
| "needs 30 soul; cannot proc otherwise"). a0 = the meter. Z set when it did
| not save him. The second and a half untouchable after it is mine.
LastRites:
    tst.b   LastR
    beq   1f
    cmpi.w  #30*256,Soul
    bcs   2f
    clr.b   LastR
    subi.w  #30*256,Soul
    move.w  #15*256,(a0)
    move.b  #90,Invuln
    moveq   #32,d0
    move.w  #180,d1
    bsr     SetMsg
    moveq   #0x27,d0
    bsr     SndPut
    moveq   #1,d0
    rts
2:  moveq   #0,d0
1:  rts

| The relics' clocks, and what they mean for this step.
RelicStep:
    lea     AmuT,a0
    moveq   #5,d0
1:  tst.w   (a0)
    beq   2f
    subq.w  #1,(a0)
2:  addq.l  #2,a0
    dbra    d0,1b
    clr.b   SlowNow
    tst.w   SlowT
    beq   3f
    move.l  Tick,d0
    divu    #10,d0
    swap    d0
    cmpi.w  #3,d0
    bcc   3f
    st      SlowNow
3:  clr.b   Safe
    clr.b   Sanct
    tst.w   CandT                       | the Black Candle: a sanctuary 28 px round where it
    beq   4f                            | stood, for 5 s (p.4)
    move.l  PlayerX,d0
    asr.l   #8,d0
    sub.w   CandX,d0
    muls    d0,d0
    move.l  PlayerY,d1
    asr.l   #8,d1
    subq.w  #8,d1
    sub.w   CandY,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #28*28,d0
    bhi   4f
    st      Sanct
    st      Safe
4:  tst.w   KeyT
    beq   5f
    st      Safe
5:  rts

TakeSym:                                | the Shoggoth Symbiote: levels as the other guns
    moveq   #6,d2
    moveq   #22,d3
    bra     TakeGun
TakeAmulet:                             | takes the next hit on the mind within 12 s (p.4)
    move.w  #720,AmuT
    moveq   #23,d0
    bra   TookRelic
TakeKey:                                | 2 s in which nothing harms him (p.4)
    move.w  #120,KeyT
    moveq   #25,d0
    bra   TookRelic
TakeDream:                              | enemies 30 % slower for 6 s (p.4)
    move.w  #360,SlowT
    moveq   #26,d0
    bra   TookRelic
TakeManu:                               | twice the weapon damage for 12 s, and twice the drain (p.4)
    move.w  #720,ManuT
    moveq   #27,d0
    bra   TookRelic
TakeHeart:                              | +1 vitality a kill for 8 s, 18 at most (p.4)
    move.w  #480,HeartT
    move.b  #18,HeartN
    moveq   #29,d0
    bra   TookRelic
TakeKnow:                               | forbidden knowledge: the design names it and gives no
    addi.w  #15*256,Soul                | effect. Mine: 15 soul for 10 sanity, never the last of it
    cmpi.w  #MAXRES,Soul
    bls   1f
    move.w  #MAXRES,Soul
1:  subi.w  #10*256,San
    bhi   2f
    move.w  #256,San
2:  moveq   #30,d0
    bra   TookRelic
TakeRites:                              | carried until it is needed, one at a time
    tst.b   LastR
    beq   1f
    moveq   #1,d0
    rts
1:  st      LastR
    moveq   #31,d0
TookRelic:
    move.w  #150,d1
    bsr     SetMsg
    moveq   #0x27,d0
    bra     Took
TakeCandle:                             | it stays where it stood, lit, for its five seconds
    move.w  #300,CandT
    move.w  P_X(a1),CandX
    move.w  P_Y(a1),CandY
    move.b  #23,P_TYPE(a1)
    move.w  #300,P_T(a1)
    clr.w   P_DRAWN(a1)
    moveq   #28,d0
    move.w  #150,d1
    bsr     SetMsg
    moveq   #0x27,d0
    bsr     Took
TakeLit:
    moveq   #1,d0
    rts

| The Shoggoth Symbiote (p.5): 20 damage each 0.55 s, a returning projectile,
| +1 soul a kill. One is out at a time. It flies 16 steps at 3.5 px a step, or
| to the first thing it strikes or a wall, then comes back to his hand at 4 px
| a step and may strike once more on the way; the speeds and reach are mine.
FireSym:
    lea     Sym,a1
    tst.b   S_ON(a1)
    bne   9f
    move.w  #8448,d0
    cmpi.b  #3,WLevel
    bcs   1f
    move.w  #7680,d0
1:  add.w   d0,FireCd
    move.w  #200,S_DMG(a1)
    cmpi.b  #2,WLevel
    bcs   2f
    move.w  #240,S_DMG(a1)
2:  move.w  S_DMG(a1),d0
    bsr     OccDmg
    move.w  d0,S_DMG(a1)
    moveq   #0,d0
    move.b  Facing,d0
    add.w   d0,d0
    lea     DirX(pc),a0
    move.w  (a0,d0.w),d3
    lea     DirY(pc),a0
    move.w  (a0,d0.w),d4
    lsr.w   #1,d0
    lea     TommyX,a0
    move.b  (a0,d0.w),d1
    ext.w   d1
    ext.l   d1
    lsl.l   #8,d1
    add.l   PlayerX,d1
    move.l  d1,S_X(a1)
    move.b  MuzzleY-MuzzleX(a0,d0.w),d1
    ext.w   d1
    ext.l   d1
    lsl.l   #8,d1
    add.l   PlayerY,d1
    move.l  d1,S_Y(a1)
    muls    #896,d3
    asr.l   #8,d3
    move.w  d3,S_VX(a1)
    muls    #896,d4
    asr.l   #8,d4
    move.w  d4,S_VY(a1)
    move.b  #1,S_ON(a1)
    move.b  #16,SymT
    clr.b   SymBk
    move.b  #4,FireFlash
    moveq   #0x25,d0
    bra     SndPut
9:  rts

SymStep:
    lea     Sym,a1
    tst.b   S_ON(a1)
    beq   9f
    cmpi.b  #2,S_ON(a1)
    beq   4f
    subq.b  #1,SymT
    beq   3f
    bsr   SymMove
    cmpi.w  #6,d2
    blt   3f
    cmpi.w  #313,d2
    bgt   3f
    cmpi.w  #28,d3
    blt   3f
    cmpi.w  #218,d3
    bgt   3f
    move.w  d2,d0
    move.w  d3,d1
    bsr     SolidAt
    bne   3f
    bsr   SymHit
    beq   9f
3:  move.b  #2,S_ON(a1)
    rts
4:  move.l  S_X(a1),d0
    asr.l   #8,d0
    move.l  S_Y(a1),d1
    asr.l   #8,d1
    move.l  PlayerX,d4
    asr.l   #8,d4
    move.l  PlayerY,d5
    asr.l   #8,d5
    subi.w  #14,d5
    move.w  d4,d6
    sub.w   d0,d6
    addq.w  #6,d6
    cmpi.w  #12,d6
    bhi   5f
    move.w  d5,d6
    sub.w   d1,d6
    addq.w  #6,d6
    cmpi.w  #12,d6
    bhi   5f
    clr.b   S_ON(a1)                    | caught
    rts
5:  move.w  #1024,d2
    bsr     Aim
    move.w  d0,S_VX(a1)
    move.w  d1,S_VY(a1)
    bsr   SymMove
    tst.b   SymBk
    bne   9f
    bsr   SymHit
    beq   9f
    st      SymBk
9:  rts
SymMove:                                | -> d2,d3 = where it is now
    move.w  S_VX(a1),d0
    ext.l   d0
    add.l   d0,S_X(a1)
    move.w  S_VY(a1),d0
    ext.l   d0
    add.l   d0,S_Y(a1)
    move.l  S_X(a1),d2
    asr.l   #8,d2
    move.l  S_Y(a1),d3
    asr.l   #8,d3
    rts
SymHit:                                 | d2,d3 = where it is -> Z clear when it struck
    move.b  S_ON(a1),d7
    move.b  #1,S_ON(a1)                 | ShotHit reads 2 as an Elder Sign
    move.w  Kills,d6
    bsr     ShotHit
    move.b  d7,S_ON(a1)
    tst.w   d0
    beq   2f
    moveq   #7,d0
    bsr     AddPart
    cmp.w   Kills,d6
    beq   1f
    cmpi.w  #MAXRES-256,Soul            | +1 soul a kill, to the meter's 100 (p.5: "capped")
    bhi   1f
    addi.w  #256,Soul
1:  moveq   #1,d0
2:  rts

| Innsmouth's tide (p.6: "Dagon tide; 45 s pulses, rising water on sides", minutes
| 1 to 4). From 1:00 the sea comes over both side walls every 45 s: two seconds
| in to 56 px, six held, two out. Standing in it halves his walk and costs 3
| sanity a second; those figures and the ten seconds are mine.
TideStep:
    clr.b   TideIn
    tst.b   Chapter
    bne   9f
    move.w  TideT,d0
    bne   2f
    tst.w   SubSec
    bne   9f
    moveq   #0,d1
    move.w  Seconds,d1
    subi.w  #60,d1
    bmi   9f
    divu    #45,d1
    swap    d1
    tst.w   d1
    bne   9f
    moveq   #6,d0
    move.w  #150,d1
    bsr     SetMsg
    moveq   #0x28,d0
    bsr     SndPut
    move.w  #600,d0
2:  subq.w  #1,d0
    move.w  d0,TideT
    move.w  #600,d1
    sub.w   d0,d1                       | steps into the pulse
    cmpi.w  #120,d1
    bls   3f
    move.w  d0,d1                       | steps left
    cmpi.w  #120,d1
    bls   3f
    moveq   #120,d1
3:  mulu    #56,d1
    divu    #120,d1
    move.w  d1,TideX
    move.l  PlayerX,d0
    asr.l   #8,d0
    move.w  d1,d2
    addq.w  #4,d2
    cmp.w   d2,d0
    blt   4f
    move.w  #316,d2
    sub.w   d1,d2
    cmp.w   d2,d0
    ble   9f
4:  st      TideIn
    moveq   #9,d0                       | stood in Dagon's tide: his page
    bsr     Meet
    move.w  Tick+2,d0
    andi.w  #15,d0
    bne   9f
    move.l  PlayerX,d2
    asr.l   #8,d2
    move.l  PlayerY,d3
    asr.l   #8,d3
    subi.w  #10,d3
    moveq   #6,d0
    bsr     AddPart
    tst.b   Safe
    bne   9f
    subi.w  #205,San                    | 3 a second
    bcc   9f
    clr.w   San
9:  rts

| Antarctica's growth (p.6: "growth ... Shub influence"; pitch p.3: "invasive
| growth and breeding swarms"). Every 40 s a seed lands clear of him, spreads
| for 3 s, lives 14 s and withers in one. Grown, it costs 8 vitality to touch,
| and it breeds a Shoggoth blob every 5 s while fewer than GROW_BROOD are about.
| p.5 has "scripted hazards, not killable"; since Leon's run of 7 Dec 2026 it
| can be shot down (ShotGrow). All figures mine.
GrowStep:
    sf      GrowOn
    cmpi.b  #2,Chapter
    bne   9f
    tst.w   SubSec
    bne   2f
    moveq   #0,d0
    move.w  Seconds,d0
    divu    #40,d0
    swap    d0
    cmpi.w  #20,d0
    bne   2f
    lea     Grows,a1
    moveq   #N_GROW-1,d7
1:  tst.w   G_T(a1)
    beq   11f
    lea     G_SIZE(a1),a1
    dbra    d7,1b
    bra   2f
11: lea     RngFx,a0
    moveq   #60,d1
    bsr     PickSpot
    bne   2f
    move.w  d0,G_X(a1)
    move.w  d1,G_Y(a1)
    move.w  #1080,G_T(a1)
    move.w  #GROW_HP,G_HP(a1)
    clr.w   G_DRAWN(a1)
    moveq   #33,d0
    move.w  #150,d1
    bsr     SetMsg
    moveq   #11,d0                      | a growth seen to spread: Shub-Niggurath's page
    bsr     Meet
2:  lea     Grows,a1
    moveq   #N_GROW-1,d7
3:  move.w  G_T(a1),d0
    beq   8f
    st      GrowOn
    subq.w  #1,d0
    move.w  d0,G_T(a1)
    cmpi.w  #60,d0
    bls   8f
    cmpi.w  #960,d0
    bhi   8f
    move.l  PlayerX,d1
    asr.l   #8,d1
    sub.w   G_X(a1),d1
    addi.w  #18,d1
    cmpi.w  #36,d1
    bhi   5f
    move.l  PlayerY,d1
    asr.l   #8,d1
    sub.w   G_Y(a1),d1
    addi.w  #16,d1
    cmpi.w  #28,d1
    bhi   5f
    move.w  d0,-(sp)
    move.w  #8*256,d0
    moveq   #40,d1
    bsr     HurtPlayer
    move.w  (sp)+,d0
5:  cmpi.w  #900,d0
    bhi   8f
    andi.l  #0xFFFF,d0
    divu    #300,d0
    swap    d0
    tst.w   d0
    bne   8f
    moveq   #5,d0
    bsr     CountType
    cmpi.w  #GROW_BROOD,d1
    bcc   8f
    lea     Enemies,a0
    moveq   #N_ENEMY-1,d1
6:  tst.b   E_TYPE(a0)
    beq   7f
    lea     E_SIZE(a0),a0
    dbra    d1,6b
    bra   8f
7:  moveq   #E_SIZE/4-1,d0
71: clr.l   (a0)+
    dbra    d0,71b
    lea     -E_SIZE(a0),a0
    move.b  #5,E_TYPE(a0)
    move.w  #200,E_HP(a0)
    moveq   #0,d0
    move.w  G_X(a1),d0
    lsl.l   #8,d0
    move.l  d0,E_X(a0)
    moveq   #0,d0
    move.w  G_Y(a1),d0
    lsl.l   #8,d0
    move.l  d0,E_Y(a0)
8:  lea     G_SIZE(a1),a1
    dbra    d7,3b
9:  rts

| A shot at a growth (Leon, 7 Dec 2026: "the unkillable monster leave you no where to go").
| a1 = the shot, d2,d3 = its pixel. A growth not yet withering stops it, loses the shot's
| damage, and at nothing withers from the picture it had reached. Z clear when it stopped
| the shot. Keeps d2-d7 and a1. A departure from p.5's "not killable", and the figures mine.
ShotGrow:
    move.l  a2,-(sp)
    lea     Grows,a2
    moveq   #N_GROW-1,d1
810: move.w G_T(a2),d0
    cmpi.w  #60,d0
    bls   814f
    move.w  d2,d0
    sub.w   G_X(a2),d0
    addi.w  #18,d0
    cmpi.w  #36,d0
    bhi   814f
    move.w  G_Y(a2),d0                  | from 4 px under its foot to 38 over it
    sub.w   d3,d0
    addq.w  #4,d0
    cmpi.w  #42,d0
    bhi   814f
    move.w  S_DMG(a1),d0
    sub.w   d0,G_HP(a2)
    bgt   813f
    moveq   #60,d0                      | grown: the six pictures backwards
    move.w  G_T(a2),d1
    cmpi.w  #900,d1
    bls   811f
    neg.w   d1                          | still spreading: back from the picture it is at
    addi.w  #1080,d1
    ext.l   d1
    divu    #30,d1
    addq.w  #1,d1
    mulu    #10,d1
    move.w  d1,d0
811: move.w d0,G_T(a2)
    tst.w   MsgT
    bne   812f
    moveq   #43,d0
    moveq   #90,d1
    bsr     SetMsg
812: moveq  #0x24,d0
    bsr     SndPut
    bra   815f
813: moveq  #0x23,d0
    bsr     SndPut
815: movea.l (sp)+,a2
    moveq   #1,d0
    rts
814: lea    G_SIZE(a2),a2
    dbra    d1,810b
    movea.l (sp)+,a2
    moveq   #0,d0
    rts

| ------------------------------------------------------------------ the tenth set
| Miskatonic's manifestation (pitch p.3: "Illusions and deceptive relics; read
| the visual tells"; p.6: "University turns inside out; Nyarlathotep copies").
| Every 45 s from 4:20 a blank mask rises over the seal for five seconds, and a
| second into it three copies of the investigator form clear of him, four once
| the room has turned. At 6:00 the room turns inside out: the second plate, and
| nothing left standing on the floor. Reading "copies" as his doubles, and
| every figure here, are mine.
NyarStep:
    cmpi.b  #1,Chapter
    bne   9f
    tst.w   SubSec
    bne   2f
    cmpi.w  #360,Seconds
    bne   1f
    move.b  #5,Arena                    | the room turns
    move.l  #ArenaSolid6,SolidPtr
    st      ArenaReq
    moveq   #36,d0
    move.w  #180,d1
    bsr     SetMsg
    moveq   #0x2A,d0
    bsr     SndPut
1:  tst.w   MaskT
    bne   2f
    moveq   #0,d0
    move.w  Seconds,d0
    subi.w  #240,d0
    divu    #45,d0
    swap    d0
    cmpi.w  #20,d0
    bne   2f
    move.w  #300,MaskT
    clr.w   MaskDrawn
    moveq   #6,d0
    bsr     Meet
    moveq   #34,d0
    move.w  #180,d1
    bsr     SetMsg
    moveq   #0x28,d0
    bsr     SndPut
2:  move.w  MaskT,d0
    beq   9f
    subq.w  #1,d0
    move.w  d0,MaskT
    cmpi.w  #240,d0
    bne   9f
    moveq   #2,d6                       | three copies, four in the turned room
    cmpi.b  #5,Arena
    bne   3f
    moveq   #3,d6
3:  lea     RngFx,a0
    moveq   #70,d1
    bsr     PickSpot
    bne   8f
    lea     Teles,a1
    moveq   #N_TELE-1,d7
4:  tst.b   P_TYPE(a1)
    beq   5f
    lea     P_SIZE(a1),a1
    dbra    d7,4b
    bra   9f
5:  move.b  #8,P_TYPE(a1)
    move.w  #60,P_T(a1)                 | it forms out of smoke in a second
    move.w  d0,P_X(a1)
    move.w  d1,P_Y(a1)
    clr.w   P_DRAWN(a1)
8:  dbra    d6,3b
9:  rts

| A copy (enemy 8) walks at him. Its hit points are its time: 20 s. Inside 40 px
| it lifts an arm, inside 24 it reaches, and its touch is a hit on the mind of
| 10 sanity that undoes it. Called from the enemy loop.
CopyTouch:
    subq.w  #1,E_HP(a4)
    bne   1f
    bsr     CopyUndo
    bra     EnemyNext
1:  tst.w   E_T(a4)
    beq   2f
    subq.w  #1,E_T(a4)
2:  move.l  E_X(a4),d0
    sub.l   PlayerX,d0
    asr.l   #8,d0
    muls    d0,d0
    move.l  E_Y(a4),d1
    sub.l   PlayerY,d1
    asr.l   #8,d1
    muls    d1,d1
    add.l   d1,d0
    cmpi.l  #40*40,d0
    scs     E_STATE(a4)
    cmpi.l  #24*24,d0
    bcc     EnemyNext
    move.w  #2,E_T(a4)
    cmpi.l  #13*13,d0
    bcc     EnemyNext
    tst.b   Invuln
    bne     EnemyNext
    move.w  #10*256,d0
    bsr     PsyHit
    beq   3f
    move.b  #39,Invuln
    moveq   #0x26,d0
    bsr     SndPut
3:  bsr     CopyUndo
    bra     EnemyNext

| a4 = a copy: it comes apart. Keeps every register but d0.
CopyUndo:
    movem.l d2-d3,-(sp)
    move.l  E_X(a4),d2
    asr.l   #8,d2
    move.l  E_Y(a4),d3
    asr.l   #8,d3
    subi.w  #14,d3
    moveq   #9,d0
    bsr     AddPart
    clr.b   E_TYPE(a4)
    movem.l (sp)+,d2-d3
    rts

| A false relic: nothing gained, 8 sanity gone unless the Amulet takes it (the
| cost is mine), and what it was shows for a moment.
TakeFalse:
    move.w  P_X(a1),d2
    move.w  P_Y(a1),d3
    moveq   #8,d0
    bsr     AddPart
    moveq   #35,d0
    move.w  #150,d1
    bsr     SetMsg
    move.w  #8*256,d0
    bsr     PsyHit
    beq   1f
    moveq   #0x26,d0
    bsr     SndPut
1:  moveq   #0,d0
    rts
