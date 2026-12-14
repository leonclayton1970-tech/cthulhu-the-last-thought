| draw.s. Turns the simulation into sprite control data.
| Positions go to the shadow tables, which Flush copies to SCB3 and SCB4 in the
| vertical blank. A sprite's tiles are written only when its picture changes.
| Each actor is two 16 px strips, two tiles tall, feet on row 30 of the cell.

| d0 = sprite, d1 = x, d2 = y, d3 = height in tiles. a2, a3 = the shadow tables.
Put1:
    add.w   d0,d0
    neg.w   d2
    addi.w  #496,d2
    andi.w  #0x1FF,d2
    lsl.w   #7,d2
    or.w    d3,d2
    move.w  d2,(a2,d0.w)
    andi.w  #0x1FF,d1
    lsl.w   #7,d1
    move.w  d1,(a3,d0.w)
    rts
| the same, with a second strip stuck to the first
Put2:
    bsr   Put1
    move.w  #0x0040,2(a2,d0.w)
    rts
Hide1:
    add.w   d0,d0
    clr.w   (a2,d0.w)
    rts
Hide2:
    add.w   d0,d0
    clr.l   (a2,d0.w)
    rts

| d0 = first sprite, d1 = first tile of a 32 x 32 frame, d2 = attribute word
| (palette << 8, bit 0 mirrors it). Frames are stored left strip then right
| strip, top tile then bottom.
Tiles2:
    lsl.w   #6,d0
    move.w  d0,(a5)
    btst    #0,d2
    bne   1f
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addq.w  #1,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addi.w  #64,d0
    move.w  d0,(a5)
    addq.w  #1,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addq.w  #1,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    rts
1:  addq.w  #2,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addq.w  #1,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addi.w  #64,d0
    move.w  d0,(a5)
    subq.w  #3,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addq.w  #1,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    rts

| The Shoggoth: 48 x 48, three strips of three tiles. d0 = first sprite, d1 = first
| tile of the picture, d2 = attribute (bit 0 mirrors), d3 = the third strip's sprite.
Tiles3:
    movem.l d4-d5,-(sp)
    moveq   #0,d4
    moveq   #3,d5
    btst    #0,d2
    beq   1f
    moveq   #6,d4                       | mirrored: the strips swap ends
    moveq   #-3,d5
1:  lsl.w   #6,d0
    move.w  d0,(a5)
    bsr   2f
    add.w   d5,d4
    addi.w  #64,d0
    move.w  d0,(a5)
    bsr   2f
    add.w   d5,d4
    lsl.w   #6,d3
    move.w  d3,(a5)
    bsr   2f
    movem.l (sp)+,d4-d5
    rts
2:  move.w  d1,-(sp)
    add.w   d4,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addq.w  #1,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    addq.w  #1,d1
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    move.w  (sp)+,d1
    rts
| One strip. d0 = sprite, d1 = its first tile, d2 = attribute, d5 = tiles - 1.
| Keeps every register but d0.
Strip:
    movem.l d1/d5,-(sp)
    lsl.w   #6,d0
    move.w  d0,(a5)
1:  move.w  d1,2(a5)
    move.w  d2,2(a5)
    addq.w  #1,d1
    dbra    d5,1b
    movem.l (sp)+,d1/d5
    rts
| The Star-spawn: 64 x 64, four strips of four tiles. d0 = the slot's first sprite
| (it and the next are the left half; SPR_ELITE and the next the right), d1 = first
| tile of the picture, d2 = attribute (bit 0 mirrors).
Tiles4:
    movem.l d3-d6,-(sp)
    move.w  d0,d6
    moveq   #0,d4
    moveq   #4,d3
    btst    #0,d2
    beq   1f
    moveq   #12,d4                      | mirrored: the strips swap ends
    moveq   #-4,d3
1:  moveq   #3,d5
    move.w  d6,d0
    bsr   2f
    move.w  d6,d0
    addq.w  #1,d0
    bsr   2f
    move.w  #SPR_ELITE,d0
    bsr   2f
    move.w  #SPR_ELITE+1,d0
    bsr   2f
    movem.l (sp)+,d3-d6
    rts
2:  move.w  d1,-(sp)
    add.w   d4,d1
    bsr     Strip
    move.w  (sp)+,d1
    add.w   d3,d4
    rts

| Where the gun's muzzle is, from the feet, by facing U UR R DR D DL L UL
MuzzleX:    .byte   6, 14, 16, 13, -4, -14, -17, -15
MuzzleY:    .byte   -28, -22, -21, -18, -14, -18, -21, -22
| The sheets draw five facings (rows: down, down-right, right, up-right, up);
| the three leftward ones are those rows mirrored.
| the same for the Thompson, held at the hip
TommyX:     .byte   8, 15, 15, 12, 4, -12, -15, -15
TommyY:     .byte   -22, -17, -14, -10, -10, -10, -14, -17
| Where the muzzle flash's centre is: seven pixels on from the muzzle
FlashX:     .byte   6, 19, 23, 18, -4, -19, -24, -20
FlashY:     .byte   -35, -27, -21, -13, -7, -13, -21, -27
TFlashX:    .byte   8, 20, 22, 17, 4, -17, -22, -20
TFlashY:    .byte   -29, -22, -14, -5, -3, -5, -14, -22
Div6Tab:    .byte   0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 5, 6, 6, 6, 6, 6, 6, 7, 7, 7, 7, 7, 7, 8, 8, 8, 8, 8, 8, 9, 9, 9, 9, 9, 9, 10, 10, 10, 10   | a walk step to its picture
DiePal:     .byte   PAL_DEEP, PAL_CULT, PAL_MIGO, PAL_HORROR
FaceRow:    .byte   4, 3, 2, 1, 0, 1, 2, 3
FaceFlip:   .byte   0, 0, 0, 0, 0, 1, 1, 1
| third sheet: the pose for the shotgun, Projector, Resonator and Black Flame
GunPose:    .byte   0, 2, 3, 4, 4
TideStrips: .byte   0, 1, 0, 0, 1, 0, 2, 0, 2, 1, 1, 1, 0, 1, 0, 0   | strip and mirror for the eight tide sprites
    .even

Draw:
    lea     Scb3S,a2
    lea     Scb4S,a3
    move.l  PlayerX,d4
    asr.l   #8,d4
    move.l  PlayerY,d5
    asr.l   #8,d5

    | ---- investigator. d0 = facing, d3 = pose, d6 = sheet, d7 = palette
    cmpi.b  #2,State                    | fallen
    bne   10f
    moveq   #0,d0
    move.b  Facing,d0
    moveq   #7,d3
    bra   16f
10: tst.b   EndT                        | 20:00: he looks up
    beq   101f
    moveq   #0,d0
    move.b  Facing,d0
    moveq   #7,d3
    bra   19f
101: tst.b  DashT                       | the dash: crouch, lunge, skid
    beq   11f
    moveq   #0,d0
    move.b  DashDir,d0
    moveq   #0,d3
    cmpi.b  #7,DashT
    bhi   16f
    moveq   #1,d3
    cmpi.b  #2,DashT
    bhi   16f
    moveq   #2,d3
    bra   16f
11: moveq   #0,d0
    move.b  Facing,d0
    moveq   #3,d3
    cmpi.b  #30,Invuln                  | just hit: knocked back for a sixth of a second,
    bcs   111f                          | then he blinks
    cmpi.b  #40,Invuln
    bcs   16f
111: tst.b  Invuln
    beq   12f
    btst    #1,Tick+3
    beq   12f
    move.w  #SPR_PLAYER,d0
    bsr     Hide2
    bra   3f
12: moveq   #5,d3
    tst.b   KneelT                      | the Necronomicon: on one knee with the book
    bne   19f
    tst.b   CastT                       | the Hand: an arm thrown forward. The Eye: arms wide
    beq   121f
    moveq   #4,d3
    cmpi.b  #1,RiteNow
    beq   19f
    moveq   #6,d3
    bra   19f
121: moveq  #4,d3
    tst.b   PulseT                      | the Elder Pulse: the sign held high
    bne   16f
    btst    #4,Pad
    bne   13f
    tst.b   FireFlash
    bne   13f
    moveq   #0,d3                       | the walk; standing is its first frame
    move.w  AnimT,d3
    divu    #6,d3
    bra   15f
13: moveq   #0,d1
    move.b  Weapon,d1
    cmpi.b  #2,d1
    bcs   130f
    lea     GunPose(pc),a0              | the later weapons are on the third sheet; only the
    moveq   #0,d3                       | shotgun has a second picture for the kick
    move.b  -2(a0,d1.w),d3
    cmpi.b  #2,d1
    bne   19f
    cmpi.b  #2,FireFlash
    bcs   19f
    addq.w  #1,d3
    bra   19f
130: moveq  #5,d3                       | gun up; the shot itself: the kick
    cmpi.b  #2,FireFlash
    bcs   14f
    moveq   #6,d3
14: tst.b   Weapon
    bne   16f
    addq.w  #1,d3                       | the revolver's two poses are on the first sheet
15: move.w  #T_INV,d6
    move.w  #PAL_INV<<8,d7
    bra   17f
19: move.w  #T_INV3,d6
    move.w  #PAL_INV3<<8,d7
    bra   17f
16: move.w  #T_INV2,d6
    move.w  #PAL_INV2<<8,d7
17: lea     FaceRow(pc),a0
    moveq   #0,d1
    move.b  (a0,d0.w),d1
    lsl.w   #3,d1                       | eight poses a row
    moveq   #0,d2
    move.b  FaceFlip-FaceRow(a0,d0.w),d2
    add.w   d3,d1
    lsl.w   #2,d1
    add.w   d6,d1
    or.w    d7,d2
    tst.b   Hero                        | the archivist's three sheets lie in the same order
    beq   748f
    addi.w  #T_ARC-T_INV,d1
    addi.w  #(PAL_ARC-PAL_INV)<<8,d2
748: cmp.w  PlayerDrawn,d1
    bne   18f
    cmp.w   PlayerAttr,d2
    beq   2f
18: move.w  d1,PlayerDrawn
    move.w  d2,PlayerAttr
    move.w  #SPR_PLAYER,d0
    bsr     Tiles2
2:  move.w  #SPR_PLAYER,d0
    move.w  d4,d1
    subi.w  #16,d1
    move.w  d5,d2
    subi.w  #30,d2
    moveq   #2,d3
    bsr     Put2
3:
    | ---- muzzle flash: the three guns only
    cmpi.b  #3,Weapon
    bcc   0f
    cmpi.b  #2,FireFlash
    bcc   1f
0:  move.w  #SPR_MUZZLE,d0
    bsr     Hide1
    bra   2f
1:  moveq   #0,d0                       | three pictures, drawn for the facing
    move.b  Facing,d0
    lea     FaceRow(pc),a0
    moveq   #0,d1
    move.b  (a0,d0.w),d1
    move.w  d1,d2
    add.w   d1,d1
    add.w   d2,d1
    moveq   #0,d2
    move.b  FaceFlip-FaceRow(a0,d0.w),d2
    moveq   #4,d3
    sub.b   FireFlash,d3
    add.w   d3,d1
    addi.w  #T_MUZZLE,d1
    ori.w   #PAL_MUZ<<8,d2
    move.w  #SPR_MUZZLE*64,(a5)
    move.w  d1,2(a5)
    move.w  d2,2(a5)
    lea     FlashX(pc),a0
    tst.b   Weapon
    beq   19f
    lea     TFlashX(pc),a0
19: move.b  (a0,d0.w),d1
    ext.w   d1
    add.w   d4,d1
    subq.w  #8,d1
    move.b  FlashY-FlashX(a0,d0.w),d2
    ext.w   d2
    add.w   d5,d2
    subq.w  #8,d2
    move.w  #SPR_MUZZLE,d0
    moveq   #1,d3
    bsr     Put1
2:
    | ---- ward aura: blinks in its last two seconds
    move.w  WardT,d0
    bne   705f
    tst.b   Safe                        | a sanctuary and the Silver Key show the same aura
    beq   1f
    move.w  #200,d0
705: cmpi.w #120,d0
    bcc   2f
    btst    #2,Tick+3
    bne   2f
1:  move.w  #SPR_WARD,d0
    bsr     Hide2
    bra   3f
2:  move.w  #SPR_WARD,d0
    move.w  d4,d1
    subi.w  #16,d1
    move.w  d5,d2
    subi.w  #29,d2
    moveq   #2,d3
    bsr     Put2
3:
    | ---- rings: one picture, sized by the hardware's shrinking
    moveq   #-1,d0
    moveq   #0,d1
    move.b  PulseT,d1
    beq   1f
    moveq   #14,d0                      | Elder Pulse, 14 steps: 8 px wide to 112
    sub.w   d1,d0
1:  move.w  PulseX,d1
    move.w  PulseY,d2
    move.w  #SPR_PULSE,d7
    bsr     RingDraw
    lea     MRings,a1
    move.w  #SPR_MRING,d7
    moveq   #N_MRING-1,d5
2:  moveq   #-1,d0
    moveq   #0,d1
    move.b  R_T(a1),d1
    beq   3f
    moveq   #10,d0                      | a Mi-Go's pulse, 10 steps: 16 px wide to 80
    sub.w   d1,d0
3:  move.w  R_X(a1),d1
    move.w  R_Y(a1),d2
    bsr     RingDraw
    addq.l  #R_SIZE,a1
    addq.w  #8,d7
    dbra    d5,2b

    | ---- enemies
    clr.b   Pool3
    clr.b   EliteOn
    lea     Enemies,a4
    move.w  #SPR_ENEMY,d7
    moveq   #N_ENEMY-1,d6
EnemyDraw:
    move.b  E_TYPE(a4),d5
    bne   1f
    move.w  d7,d0
    bsr     Hide2
    bra   8f
1:  cmpi.b  #6,d5
    beq   10f
    cmpi.b  #8,d5
    beq   10f
    cmpi.b  #4,d5
    bcc   45f
10: moveq   #0,d0                       | row and mirror from the facing
    move.b  E_FACE(a4),d0
    lea     FaceRow(pc),a0
    moveq   #0,d1
    move.b  (a0,d0.w),d1
    lsl.w   #3,d1
    moveq   #0,d4
    move.b  FaceFlip-FaceRow(a0,d0.w),d4
    cmpi.b  #2,d5
    beq   3f
    bhi   4f
    tst.w   E_T(a4)                     | Deep One: the strike, claws back, or the walk
    beq   11f
    addq.w  #7,d1
    bra   2f
11: tst.b   E_STATE(a4)
    beq   12f
    addq.w  #6,d1
    bra   2f
12: moveq   #0,d0
    move.w  E_ANIM(a4),d0
    lea     Div6Tab,a0                  | a sixth of it, looked up
    move.b  (a0,d0.w),d0
    add.w   d0,d1
2:  lsl.w   #2,d1
    addi.w  #T_DEEP,d1
    move.w  #PAL_DEEP<<8,d2
    bra   5f
3:  move.w  #PAL_CULT<<8,d2             | cultist
    move.b  E_STATE(a4),d0
    bne   31f
    moveq   #0,d0                       | gliding
    move.w  E_ANIM(a4),d0
    lea     Div6Tab,a0                  | a sixth of it, looked up
    move.b  (a0,d0.w),d0
    add.w   d0,d1
    bra   33f
31: cmpi.b  #1,d0
    bne   32f
    addq.w  #6,d1                       | the chant: arm up, and it glows in pulses
    btst    #2,Tick+3
    beq   33f
    move.w  #PAL_WARN<<8,d2
    bra   33f
32: cmpi.w  #60,E_T(a4)                 | the cast, held a third of a second, then it stands
    bls   33f
    addq.w  #7,d1
33: lsl.w   #2,d1
    addi.w  #T_CULT,d1
    bra   5f
4:  cmpi.b  #8,d5
    bne   733f
    tst.w   E_T(a4)                     | a copy: reaching, an arm lifting, or the walk
    beq   734f
    addq.w  #7,d1
    bra   736f
734: tst.b  E_STATE(a4)
    beq   735f
    addq.w  #6,d1
    bra   736f
735: moveq  #0,d0
    move.w  E_ANIM(a4),d0
    lea     Div6Tab,a0                  | a sixth of it, looked up
    move.b  (a0,d0.w),d0
    add.w   d0,d1
736: lsl.w  #2,d1
    addi.w  #T_COPY,d1
    move.w  #PAL_COPY<<8,d2
    tst.b   Hero                        | it wears the face of whoever is being played
    beq   5f
    addi.w  #T_COPY2-T_COPY,d1
    move.w  #PAL_COPY2<<8,d2
    bra   5f
733: cmpi.b #6,d5
    bne   40f
    move.w  #PAL_HORROR<<8,d2           | Hunting Horror: five flight pictures, then the coil,
    moveq   #0,d0                       | the charge and the recovery by state
    move.b  E_STATE(a4),d0
    beq   441f
    addq.w  #4,d0
    add.w   d0,d1
    bra   442f
441: move.w E_ANIM(a4),d0
    lea     Div6Tab,a0                  | a sixth of it, looked up
    move.b  (a0,d0.w),d0
    add.w   d0,d1
442: lsl.w  #2,d1
    addi.w  #T_HORROR,d1
    bra   5f
40: move.w  #PAL_MIGO<<8,d2             | Mi-Go: gathering, the release, or the wingbeat
    move.b  E_STATE(a4),d0
    beq   42f
    cmpi.b  #1,d0
    bne   41f
    addq.w  #6,d1
    bra   43f
41: cmpi.w  #60,E_T(a4)
    bls   42f
    addq.w  #7,d1
    bra   43f
42: moveq   #0,d0
    move.w  E_ANIM(a4),d0
    lea     Div6Tab,a0                  | a sixth of it, looked up
    move.b  (a0,d0.w),d0
    add.w   d0,d1
43: lsl.w   #2,d1
    addi.w  #T_MIGO,d1
    bra   5f
45: moveq   #0,d4                       | Shoggoth and its blobs: no facings; drawn reaching
    tst.b   E_FLIP(a4)                  | right, mirrored when it goes left
    bne   46f
    moveq   #1,d4
46: cmpi.b  #7,d5
    beq   49f
    moveq   #0,d1
    move.w  E_ANIM(a4),d1
    lea     Div6Tab,a0
    move.b  (a0,d1.w),d1
    ext.l   d1
    cmpi.b  #5,d5
    beq   48f
    move.b  E_STATE(a4),d0              | creeping, the lash (pictures 8 to 15) or the split (16 to 23)
    beq   47f
    moveq   #24,d1
    sub.w   E_T(a4),d1
    divu    #3,d1
    ext.l   d1
    lsl.w   #3,d0
    add.w   d0,d1
47: mulu    #9,d1
    addi.w  #T_SHOG,d1
    move.w  #PAL_SHOG<<8,d2
    bra   5f
48: lsl.w   #2,d1
    addi.w  #T_BLOB,d1
    move.w  #PAL_BLOB<<8,d2
    bra   5f
49: moveq   #0,d1                       | Star-spawn: the walk, or the slam, roar or fall by state
    move.b  E_STATE(a4),d0
    bne   491f
    move.w  E_ANIM(a4),d1
    lea     Div6Tab,a0
    move.b  (a0,d1.w),d1
    ext.l   d1
    bra   492f
491: moveq  #48,d1
    sub.w   E_T(a4),d1
    divu    #6,d1
    ext.l   d1
    cmpi.w  #7,d1
    bls   493f
    moveq   #7,d1
493: andi.w #3,d0
    lsl.w   #3,d0
    add.w   d0,d1
492: lsl.w  #4,d1
    addi.w  #T_SPAWN,d1
    move.w  #PAL_SPAWN<<8,d2
5:  tst.b   E_FLASH(a4)
    beq   50f
    move.w  #PAL_FLASH<<8,d2
    bra   51f
50: tst.b   E_BURN(a4)                  | alight: it flickers violet
    beq   51f
    btst    #2,Tick+3
    beq   51f
    move.w  #PAL_BURN<<8,d2
51: or.w    d4,d2
6:  cmpi.b  #4,E_TYPE(a4)
    beq   64f
    cmpi.b  #7,E_TYPE(a4)
    beq   66f
    cmp.w   E_DRAWN(a4),d1
    bne   61f
    cmp.w   E_DATTR(a4),d2
    beq   7f
61: move.w  d1,E_DRAWN(a4)
    move.w  d2,E_DATTR(a4)
    move.w  d7,d0
    bsr     Tiles2
7:  move.l  E_X(a4),d1
    asr.l   #8,d1
    subi.w  #16,d1
    move.l  E_Y(a4),d2
    asr.l   #8,d2
    subi.w  #30,d2
    cmpi.b  #3,E_TYPE(a4)               | a Mi-Go and a Hunting Horror hang in the air
    beq   70f
    cmpi.b  #6,E_TYPE(a4)
    bne   71f
70: subq.w  #6,d2
71: move.w  d7,d0
    moveq   #2,d3
    bsr     Put2
    bra   8f
64: move.w  d1,E_DRAWN(a4)              | Shoggoth: three strips of three tiles, written every
    move.w  d2,E_DATTR(a4)              | frame because its third strip is handed out afresh
    moveq   #0,d3
    move.b  Pool3,d3
    cmpi.w  #4,d3
    bcs   641f
    moveq   #3,d3
641: addq.b #1,Pool3
    addi.w  #SPR_ENEMY3,d3
    move.w  d3,-(sp)
    move.w  d7,d0
    bsr     Tiles3
    move.l  E_X(a4),d1                  | lowest point on row 46
    asr.l   #8,d1
    subi.w  #24,d1
    move.l  E_Y(a4),d2
    asr.l   #8,d2
    subi.w  #46,d2
    move.w  d7,d0
    moveq   #3,d3
    bsr     Put2
    move.w  (sp)+,d0
    move.l  E_X(a4),d1
    asr.l   #8,d1
    addq.w  #8,d1
    move.l  E_Y(a4),d2
    asr.l   #8,d2
    subi.w  #46,d2
    moveq   #3,d3
    bsr     Put1
    bra   8f
66: move.w  d1,E_DRAWN(a4)              | Star-spawn: four strips of four tiles, lowest point on
    move.w  d2,E_DATTR(a4)              | row 62; only one can be shown
    tst.b   EliteOn
    beq   661f
    move.w  d7,d0
    bsr     Hide2
    bra   8f
661: st     EliteOn
    move.w  d7,d0
    bsr     Tiles4
    move.l  E_X(a4),d1
    asr.l   #8,d1
    subi.w  #32,d1
    move.l  E_Y(a4),d2
    asr.l   #8,d2
    subi.w  #62,d2
    move.w  d7,d0
    moveq   #4,d3
    bsr     Put2
    move.l  E_X(a4),d1
    asr.l   #8,d1
    move.l  E_Y(a4),d2
    asr.l   #8,d2
    subi.w  #62,d2
    move.w  #SPR_ELITE,d0
    moveq   #4,d3
    bsr     Put2
8:  lea     E_SIZE(a4),a4
    addq.w  #2,d7
    dbra    d6,EnemyDraw
    moveq   #0,d1                       | third strips and the elite's half nobody took
    move.b  Pool3,d1
1:  cmpi.w  #4,d1
    bcc   2f
    move.w  d1,d0
    addi.w  #SPR_ENEMY3,d0
    bsr     Hide1
    addq.w  #1,d1
    bra   1b
2:  tst.b   EliteOn
    bne   3f
    move.w  #SPR_ELITE,d0
    bsr     Hide2
3:
    | ---- the Star-spawn's tentacles: 48 x 48, three strips stuck together
    lea     Tents,a1
    move.w  #SPR_TENT,d7
    moveq   #N_TENT-1,d6
1:  move.w  TN_T(a1),d0
    bne   20f
    move.w  d7,d0
    add.w   d0,d0
    clr.w   (a2,d0.w)
    clr.l   2(a2,d0.w)
    bra   4f
20: cmpi.w  #40,d0
    bls   3f
    move.w  #T_WARN48,d1                | not up yet: the mark where it will come
    move.w  #PAL_WARNM<<8,d2
    move.w  d7,d0
    move.w  d7,d3
    addq.w  #2,d3
    bsr     Tiles3
    move.w  TN_X(a1),d1
    subi.w  #24,d1
    move.w  TN_Y(a1),d2
    subi.w  #26,d2
    move.w  d7,d0
    moveq   #3,d3
    bsr     Put2
    move.w  #0x0040,4(a2,d0.w)
    bra   4f
3:  moveq   #40,d1
    sub.w   d0,d1
    divu    #5,d1
    ext.l   d1
    mulu    #9,d1
    addi.w  #T_TENT,d1
    move.w  #PAL_TENT<<8,d2
    tst.b   TN_FLIP(a1)
    beq   31f
    addq.w  #1,d2
31: move.w  d7,d0
    move.w  d7,d3
    addq.w  #2,d3
    bsr     Tiles3
    move.w  TN_X(a1),d1
    subi.w  #24,d1
    move.w  TN_Y(a1),d2
    subi.w  #46,d2
    move.w  d7,d0
    moveq   #3,d3
    bsr     Put2
    move.w  #0x0040,4(a2,d0.w)
4:  addq.l  #TN_SIZE,a1
    addq.w  #3,d7
    dbra    d6,1b

    | ---- Antarctica's growth, on the last three tentacle slots: six pictures spreading
    | (30 steps each), six alive (8 steps each, round again), then the first six backwards
    lea     Grows,a1
    move.w  #SPR_TENT+15,d7
    moveq   #N_GROW-1,d6
711: moveq  #0,d1
    move.w  G_T(a1),d0
    beq   716f
    cmpi.w  #900,d0
    bls   712f
    move.w  #1080,d1
    sub.w   d0,d1
    divu    #30,d1
    bra   714f
712: cmpi.w #60,d0
    bhi   715f
    move.w  d0,d1
    subq.w  #1,d1
    divu    #10,d1
    bra   714f
715: move.w d0,d1
    lsr.w   #3,d1
    divu    #6,d1
    swap    d1
    addq.w  #6,d1
714: mulu   #9,d1
    addi.w  #T_GROW,d1
    cmp.w   G_DRAWN(a1),d1
    beq   717f
    move.w  d1,G_DRAWN(a1)
    move.w  #PAL_GROW<<8,d2
    move.w  d7,d0
    move.w  d7,d3
    addq.w  #2,d3
    bsr     Tiles3
717: move.w G_X(a1),d1
    subi.w  #24,d1
    move.w  G_Y(a1),d2
    subi.w  #34,d2
    move.w  d7,d0
    moveq   #3,d3
    bsr     Put2
    move.w  #0x0040,4(a2,d0.w)
716: lea    G_SIZE(a1),a1
    addq.w  #3,d7
    dbra    d6,711b

    | ---- Miskatonic's mask over the seal, on the first four tentacle sprites: four
    | pictures rising (8 steps each), four hanging, then the first four backwards
    move.w  MaskT,d0
    beq   746f
    move.w  #300,d1
    sub.w   d0,d1
    cmpi.w  #32,d1
    bcc   743f
    lsr.w   #3,d1
    bra   745f
743: cmpi.w #32,d0
    bhi   744f
    move.w  d0,d1
    subq.w  #1,d1
    lsr.w   #3,d1
    bra   745f
744: lsr.w  #3,d1
    andi.w  #3,d1
    addq.w  #4,d1
745: addq.w #1,d1
    cmp.w   MaskDrawn,d1
    beq   747f
    move.w  d1,MaskDrawn
    subq.w  #1,d1
    lsl.w   #4,d1
    addi.w  #T_MASK,d1
    move.w  #PAL_MASK<<8,d2
    moveq   #3,d5
    move.w  #SPR_TENT,d0
    bsr     Strip
    addq.w  #4,d1
    move.w  #SPR_TENT+1,d0
    bsr     Strip
    addq.w  #4,d1
    move.w  #SPR_TENT+2,d0
    bsr     Strip
    addq.w  #4,d1
    move.w  #SPR_TENT+3,d0
    bsr     Strip
747: move.w #SPR_TENT,d0
    move.w  #160-32,d1
    move.w  #133-62,d2
    moveq   #4,d3
    bsr     Put1
    move.w  #0x0040,2(a2,d0.w)
    move.w  #0x0040,4(a2,d0.w)
    move.w  #0x0040,6(a2,d0.w)
746:
    | ---- R'lyeh's bolt: the mark from the moment it is called, the bolt for its last 8 steps
    tst.w   StormT
    bne   1f
    move.w  #SPR_STORM,d0
    bsr     Hide2
    move.w  #SPR_STORM+2,d0
    bsr     Hide1
    bra   3f
1:  move.w  #SPR_STORM,d0
    move.w  #T_WARNM,d1
    move.w  #PAL_WARNM<<8,d2
    bsr     Tiles2
    move.w  StormX,d1
    subi.w  #16,d1
    move.w  StormY,d2
    subi.w  #18,d2
    move.w  #SPR_STORM,d0
    moveq   #2,d3
    bsr     Put2
    cmpi.w  #8,StormT
    bls   2f
    move.w  #SPR_STORM+2,d0
    bsr     Hide1
    bra   3f
2:  move.w  #SPR_STORM+2,d0
    move.w  #T_STORM,d1
    move.w  #PAL_STORM<<8,d2
    moveq   #3,d5
    bsr     Strip
    move.w  StormX,d1
    subq.w  #8,d1
    move.w  StormY,d2
    subi.w  #62,d2
    move.w  #SPR_STORM+2,d0
    moveq   #4,d3
    bsr     Put1
3:

    | ---- the Resonator's waves: 32 x 32, turned to the way they fly
    lea     Waves,a1
    move.w  #SPR_WAVE,d7
    moveq   #N_WAVE-1,d6
1:  tst.b   W_T(a1)
    bne   2f
    move.w  d7,d0
    bsr     Hide2
    bra   3f
2:  moveq   #0,d0
    move.b  W_DIR(a1),d0
    lea     FaceRow(pc),a0
    moveq   #0,d1
    move.b  (a0,d0.w),d1
    lsl.w   #2,d1
    addi.w  #T_WAVE,d1
    moveq   #0,d2
    move.b  FaceFlip-FaceRow(a0,d0.w),d2
    ori.w   #PAL_WAVE<<8,d2
    move.w  d7,d0
    bsr     Tiles2
    move.l  W_X(a1),d1
    asr.l   #8,d1
    subi.w  #16,d1
    move.l  W_Y(a1),d2
    asr.l   #8,d2
    subi.w  #16,d2
    move.w  d7,d0
    moveq   #2,d3
    bsr     Put2
3:  lea     W_SIZE(a1),a1
    addq.w  #2,d7
    dbra    d6,1b

    | ---- the Black Flame: 48 x 48, its root at the muzzle and its cell 16 px on
    moveq   #0,d0
    move.b  FlameT,d0
    bne   1f
    move.w  #SPR_FLAME*2,d0
    clr.w   (a2,d0.w)
    clr.l   2(a2,d0.w)
    bra   2f
1:  subq.w  #1,d0
    lsr.w   #2,d0                       | picture 0..5
    moveq   #0,d4
    move.b  Facing,d4
    lea     FaceRow(pc),a0
    moveq   #0,d1
    move.b  (a0,d4.w),d1
    mulu    #6,d1
    add.w   d0,d1
    mulu    #9,d1
    addi.w  #T_FLAME,d1
    moveq   #0,d2
    move.b  FaceFlip-FaceRow(a0,d4.w),d2
    ori.w   #PAL_FLAME<<8,d2
    move.w  #SPR_FLAME,d0
    move.w  #SPR_FLAME+2,d3
    bsr     Tiles3
    lea     TommyX(pc),a0
    move.b  (a0,d4.w),d1
    ext.w   d1
    move.b  TommyY-TommyX(a0,d4.w),d2
    ext.w   d2
    add.w   d4,d4
    lea     DirX,a0
    move.w  (a0,d4.w),d0
    asr.w   #4,d0
    add.w   d0,d1
    move.w  16(a0,d4.w),d0
    asr.w   #4,d0
    add.w   d0,d2
    move.l  PlayerX,d0
    asr.l   #8,d0
    add.w   d0,d1
    subi.w  #24,d1
    move.l  PlayerY,d0
    asr.l   #8,d0
    add.w   d0,d2
    subi.w  #24,d2
    move.w  #SPR_FLAME,d0
    moveq   #3,d3
    bsr     Put2
    move.w  #0x0040,4(a2,d0.w)
2:
    | ---- the rite: the Hand and the Eye are 64 x 64, the Necronomicon 48 x 48
    moveq   #0,d0
    move.b  RiteT,d0
    bne   1f
    move.w  #SPR_RITE*2,d0
    clr.l   (a2,d0.w)
    clr.l   4(a2,d0.w)
    bra   9f
1:  cmpi.b  #2,RiteNow
    beq   3f
    bhi   5f
    moveq   #40,d1                      | the Hand: eight pictures, five steps each, standing
    sub.w   d0,d1                       | on its crack
    divu    #5,d1
    lsl.w   #4,d1
    addi.w  #T_HAND,d1
    move.w  #PAL_HAND<<8,d2
    move.w  RiteX,d4
    subi.w  #32,d4
    move.w  RiteY,d6
    subi.w  #62,d6
    bra   4f
3:  move.l  #138,d1                     | the Eye: opens over 32 steps, looks about, shuts
    sub.w   d0,d1                       | over the last 16
    cmpi.w  #32,d1
    bcc   31f
    lsr.w   #2,d1
    bra   33f
31: cmpi.w  #122,d1
    bcc   32f
    divu    #18,d1
    clr.w   d1
    swap    d1
    divu    #6,d1
    addq.w  #5,d1
    bra   33f
32: subi.w  #122,d1
    lsr.w   #2,d1
    addq.w  #8,d1
33: lsl.w   #4,d1
    addi.w  #T_EYE,d1
    move.w  #PAL_EYE<<8,d2
    move.w  RiteX,d4
    subi.w  #32,d4
    move.w  RiteY,d6
    subi.w  #32,d6
4:  moveq   #3,d5                       | four strips of four tiles
    moveq   #3,d7
    move.w  #SPR_RITE,d3
41: move.w  d3,d0
    bsr     Strip
    addq.w  #4,d1
    addq.w  #1,d3
    dbra    d7,41b
    move.w  d4,d1
    move.w  d6,d2
    move.w  #SPR_RITE,d0
    moveq   #4,d3
    bsr     Put2
    move.w  #0x0040,4(a2,d0.w)
    move.w  #0x0040,6(a2,d0.w)
    bra   9f
5:  moveq   #48,d1                      | the book: eight pictures, six steps each, over his head
    sub.w   d0,d1
    divu    #6,d1
    mulu    #9,d1
    addi.w  #T_BOOK,d1
    move.w  #PAL_BOOK<<8,d2
    moveq   #2,d5
    moveq   #2,d7
    move.w  #SPR_RITE,d3
51: move.w  d3,d0
    bsr     Strip
    addq.w  #3,d1
    addq.w  #1,d3
    dbra    d7,51b
    move.w  RiteX,d1
    subi.w  #24,d1
    move.w  RiteY,d2
    subi.w  #72,d2
    cmpi.w  #26,d2
    bge   52f
    moveq   #26,d2
52: move.w  #SPR_RITE,d0
    moveq   #3,d3
    bsr     Put2
    move.w  #0x0040,4(a2,d0.w)
    clr.w   6(a2,d0.w)
9:
    | ---- the Symbiote in flight: eight pictures, four steps each
    lea     Sym,a1
    tst.b   S_ON(a1)
    bne   721f
    move.w  #SPR_SYM,d0
    bsr     Hide2
    bra   723f
721: move.w Tick+2,d1
    lsr.w   #2,d1
    andi.w  #7,d1
    lsl.w   #2,d1
    addi.w  #T_SYM,d1
    cmp.w   SymDrawn,d1
    beq   722f
    move.w  d1,SymDrawn
    move.w  #PAL_SYM<<8,d2
    move.w  #SPR_SYM,d0
    bsr     Tiles2
722: move.l S_X(a1),d1
    asr.l   #8,d1
    subi.w  #16,d1
    move.l  S_Y(a1),d2
    asr.l   #8,d2
    subi.w  #16,d2
    move.w  #SPR_SYM,d0
    moveq   #2,d3
    bsr     Put2
723:
    | ---- Innsmouth's tide, on the first Mi-Go ring's eight sprites (there are no Mi-Go
    | yet): four strips a side, 14 tiles tall, the 64-line picture stacked. A side is one
    | mirrored strip of plain water, then the picture's three; the right side is the left
    | mirrored. Six pictures, eight steps each.
    move.w  TideX,d6
    beq   729f
    moveq   #0,d0
    move.w  Tick+2,d0
    lsr.w   #3,d0
    divu    #6,d0
    swap    d0
    addq.w  #1,d0
    cmp.w   TideDrawn,d0
    beq   727f
    move.w  d0,TideDrawn
    subq.w  #1,d0
    mulu    #12,d0
    addi.w  #T_TIDE,d0
    move.w  d0,d3
    move.w  #SCB2+SPR_MRING,(a5)
    moveq   #7,d2
724: move.w #0x0FFF,2(a5)
    dbra    d2,724b
    lea     TideStrips(pc),a0
    move.w  #SPR_MRING*64,d1
    moveq   #7,d2
725: move.w d1,(a5)
    moveq   #0,d0
    move.b  (a0)+,d0
    lsl.w   #2,d0
    add.w   d3,d0
    moveq   #0,d7
    move.b  (a0)+,d7
    ori.w   #PAL_TIDE<<8,d7
    moveq   #0,d5
726: move.w d5,d4
    andi.w  #3,d4
    add.w   d0,d4
    move.w  d4,2(a5)
    move.w  d7,2(a5)
    addq.w  #1,d5
    cmpi.w  #14,d5
    bcs   726b
    addi.w  #64,d1
    dbra    d2,725b
727: move.w #SPR_MRING,d0               | left: slides in from behind the wall
    move.w  d6,d1
    subi.w  #56,d1
    moveq   #0,d2
    moveq   #14,d3
    bsr     Put1
    move.w  #0x0040,2(a2,d0.w)
    move.w  #0x0040,4(a2,d0.w)
    move.w  #0x0040,6(a2,d0.w)
    move.w  #SPR_MRING+4,d0             | right
    move.w  #312,d1
    sub.w   d6,d1
    moveq   #0,d2
    moveq   #14,d3
    bsr     Put1
    move.w  #0x0040,2(a2,d0.w)
    move.w  #0x0040,4(a2,d0.w)
    move.w  #0x0040,6(a2,d0.w)
    bra   728f
729: clr.w  TideDrawn
728:
    | ---- shots
    lea     PShots,a1
    move.w  #SPR_PSHOT,d7
    moveq   #N_PSHOT-1,d6
    bsr   DrawShots
    lea     EShots,a1
    move.w  #SPR_ESHOT,d7
    moveq   #N_ESHOT-1,d6
    bsr   DrawShots
    bra   DrawRelics

| d0 = strip width - 1 (0..15), or negative to hide it; d1,d2 = centre;
| d7 = first of its 8 sprites. Keeps d4, d5, d7, a1.
RingDraw:
    tst.w   d0
    bpl   1f
    move.w  d7,d0
    add.w   d0,d0
    lea     (a2,d0.w),a0
    clr.l   (a0)+
    clr.l   (a0)+
    clr.l   (a0)+
    clr.l   (a0)+
    rts
1:  move.w  d0,d6
    addq.w  #1,d6
    lsl.w   #3,d6                       | width now
    move.w  d6,d3
    add.w   d3,d3
    subq.w  #1,d3                       | vertical shrink: 255 would be 128 px tall
    lsl.w   #8,d0
    or.w    d3,d0
    movea.l QPtr,a0
    move.w  d7,d3
    addi.w  #SCB2,d3
    move.w  d3,(a0)+
    move.w  #7,(a0)+
    moveq   #7,d3
2:  move.w  d0,(a0)+
    dbra    d3,2b
    move.l  a0,QPtr
    lsr.w   #1,d6
    sub.w   d6,d1
    sub.w   d6,d2
    move.w  d7,d0
    moveq   #8,d3
    bsr     Put1
    move.w  d7,d0
    add.w   d0,d0
    lea     2(a2,d0.w),a0
    moveq   #6,d1
3:  move.w  #0x0040,(a0)+
    dbra    d1,3b
    rts

DrawShots:
1:  tst.b   S_ON(a1)
    bne   2f
    move.w  d7,d0
    bsr     Hide1
    bra   3f
2:  move.l  S_X(a1),d1
    asr.l   #8,d1
    subq.w  #8,d1
    move.l  S_Y(a1),d2
    asr.l   #8,d2
    subq.w  #8,d2
    move.w  d7,d0
    moveq   #1,d3
    bsr     Put1
3:  lea     S_SIZE(a1),a1
    addq.w  #1,d7
    dbra    d6,1b
    rts

DrawRelics:
    | ---- relics: blink in their last two seconds (p.4)
    lea     Picks,a1
    move.w  #SPR_PICK,d7
    moveq   #N_PICK-1,d6
1:  moveq   #0,d5
    move.b  P_TYPE(a1),d5
    beq   2f
    tst.b   P_HID(a1)                   | a hidden relic shows only under 60 sanity
    beq   767f
    cmpi.b  #2,Band
    bcs   2f
767: cmpi.w #120,P_T(a1)
    bcc   3f
    btst    #2,Tick+3
    beq   3f
2:  move.w  d7,d0
    bsr     Hide2
    bra   5f
3:  cmpi.w  #24,d5                      | a false relic: two pictures in turn, so its broken
    bcs   741f                          | outline crawls
    move.w  d5,d1
    subi.w  #24,d1
    add.w   d1,d1
    btst    #4,Tick+3
    beq   742f
    addq.w  #1,d1
742: move.w d1,d0
    addi.w  #64,d0
    cmp.w   P_DRAWN(a1),d0
    beq   4f
    move.w  d0,P_DRAWN(a1)
    lsl.w   #2,d1
    addi.w  #T_FALSE,d1
    move.w  d5,d2
    addi.w  #PAL_PICK4-24,d2
    lsl.w   #8,d2
    move.w  d7,d0
    bsr     Tiles2
    bra   4f
741: cmp.w  P_DRAWN(a1),d5
    beq   4f
    move.w  d5,P_DRAWN(a1)
    move.w  d5,d1
    cmpi.w  #23,d1                      | a lit candle is the candle
    bne   706f
    moveq   #19,d1
706: subq.w #1,d1
    move.w  d1,d2
    lsl.w   #2,d1
    addi.w  #T_PICK,d1
    addi.w  #PAL_PICK,d2
    cmpi.w  #PAL_PICK+7,d2              | the later relics keep their colours further up, in
    bcs   30f                           | two more runs
    addi.w  #PAL_PICK2-PAL_PICK-7,d2
    cmpi.w  #PAL_PICK2+6,d2
    bcs   30f
    addi.w  #PAL_PICK3-PAL_PICK2-6,d2
30: lsl.w   #8,d2
    move.w  d7,d0
    bsr     Tiles2
4:  move.w  P_X(a1),d1
    subi.w  #16,d1
    move.w  P_Y(a1),d2
    subi.w  #16,d2
    move.w  d7,d0
    moveq   #2,d3
    bsr     Put2
5:  lea     P_SIZE(a1),a1
    addq.w  #2,d7
    dbra    d6,1b

    | ---- summoning marks: the circle draws itself where the thing will stand
    lea     Teles,a1
    move.w  #SPR_TELE,d7
    moveq   #N_TELE-1,d6
1:  tst.b   P_TYPE(a1)
    bne   3f
    move.w  d7,d0
    bsr     Hide2
    bra   4f
737: moveq  #0,d0                       | a copy forming: 60 steps down to 1, six pictures,
    move.w  P_T(a1),d0                  | standing where it will walk from
    subq.w  #1,d0
    divu    #10,d0
    moveq   #6,d1
    sub.w   d0,d1
    cmp.w   P_DRAWN(a1),d1
    beq   738f
    move.w  d1,P_DRAWN(a1)
    tst.b   Hero                        | it forms in the shape of whoever is played
    beq   763f
    subq.w  #1,d1
    lsl.w   #2,d1
    addi.w  #T_NYAR2,d1
    move.w  #PAL_NYAR2<<8,d2
    bra   764f
763: addq.w #5,d1
    lsl.w   #2,d1
    addi.w  #T_NYAR,d1
    move.w  #PAL_NYAR<<8,d2
764: move.w d7,d0
    bsr     Tiles2
738: move.w P_X(a1),d1
    subi.w  #16,d1
    move.w  P_Y(a1),d2
    subi.w  #30,d2
    move.w  d7,d0
    moveq   #2,d3
    bsr     Put2
    bra   4f
3:  cmpi.b  #8,P_TYPE(a1)
    beq   737b
    moveq   #0,d0                       | 30 steps down to 1: six pictures
    move.w  P_T(a1),d0
    subq.w  #1,d0
    divu    #5,d0
    moveq   #6,d1
    sub.w   d0,d1                       | picture + 1
    cmp.w   P_DRAWN(a1),d1
    beq   31f
    move.w  d1,P_DRAWN(a1)
    subq.w  #1,d1
    lsl.w   #2,d1
    addi.w  #T_TELE,d1
    move.w  #PAL_MARK<<8,d2
    move.w  d7,d0
    bsr     Tiles2
31: move.w  P_X(a1),d1
    subi.w  #16,d1
    move.w  P_Y(a1),d2
    subi.w  #18,d2
    move.w  d7,d0
    moveq   #2,d3
    bsr     Put2
4:  lea     P_SIZE(a1),a1
    addq.w  #2,d7
    dbra    d6,1b

    | ---- sparks (four pictures in ten steps) and death splashes (six in 24)
    lea     Parts,a1
    move.w  #SPR_PART,d7
    moveq   #N_PART-1,d6
1:  tst.b   P_TYPE(a1)
    bne   2f
    move.w  d7,d0
    bsr     Hide2
    bra   5f
2:  cmpi.b  #2,P_TYPE(a1)
    bcc   21f
    moveq   #10,d0
    sub.w   P_T(a1),d0
    divu    #3,d0
    lsl.w   #2,d0
    addi.w  #T_SPARK,d0
    move.w  #PAL_SPARK<<8,d2
    bra   22f
21: cmpi.b  #3,P_TYPE(a1)
    beq   23f
    bhi   24f
    moveq   #24,d0
    sub.w   P_T(a1),d0
    lsr.w   #2,d0
    lsl.w   #2,d0
    addi.w  #T_SPLAT,d0
    move.w  #PAL_SPLAT<<8,d2
    bra   22f
23: moveq   #24,d0                      | a blob going to a puddle: eight pictures
    sub.w   P_T(a1),d0
    divu    #3,d0
    addq.w  #8,d0
    lsl.w   #2,d0
    addi.w  #T_BLOB,d0
    move.w  #PAL_BLOB<<8,d2
    bra   22f
24: cmpi.b  #8,P_TYPE(a1)
    bcs   739f
    moveq   #36,d0                      | 8 a false relic found out, 9 a copy undone: six
    sub.w   P_T(a1),d0                  | pictures of six steps
    divu    #6,d0
    cmpi.b  #10,P_TYPE(a1)              | 10 to 13 a Deep One, a cultist, a Mi-Go or a Hunting
    bcs   751f                          | Horror dying, six pictures each in its own palette
    moveq   #0,d1
    move.b  P_TYPE(a1),d1
    subi.w  #10,d1
    lea     DiePal(pc),a0
    moveq   #0,d2
    move.b  (a0,d1.w),d2
    lsl.w   #8,d2
    mulu    #6,d1
    add.w   d1,d0
    lsl.w   #2,d0
    addi.w  #T_DIE,d0
    bra   22f
751: cmpi.b #9,P_TYPE(a1)
    bne   740f
    tst.b   Hero                        | and is undone in it
    beq   761f
    addq.w  #6,d0
    lsl.w   #2,d0
    addi.w  #T_NYAR2,d0
    move.w  #PAL_NYAR2<<8,d2
    bra   22f
761: addi.w #12,d0
740: lsl.w  #2,d0
    addi.w  #T_NYAR,d0
    move.w  #PAL_NYAR<<8,d2
    bra   22f
739: cmpi.b #6,P_TYPE(a1)
    bcs   707f
    moveq   #24,d0                      | 6 the tide's splash, 7 the Symbiote striking: six
    sub.w   P_T(a1),d0                  | pictures each
    lsr.w   #2,d0
    lsl.w   #2,d0
    move.w  #PAL_SPLASHW<<8,d2
    cmpi.b  #6,P_TYPE(a1)
    bne   708f
    addi.w  #T_SPLASHW,d0
    bra   22f
708: addi.w #T_SYM+32,d0
    move.w  #PAL_SYM<<8,d2
    bra   22f
707: cmpi.b #5,P_TYPE(a1)
    bne   26f
    moveq   #24,d0                      | a page of the Necronomicon: it falls, strikes at the
    sub.w   P_T(a1),d0                  | fourth picture and burns away
    lsr.w   #2,d0
    lsl.w   #2,d0
    addi.w  #T_PAGE,d0
    move.w  #PAL_PAGE<<8,d2
    bra   22f
26: moveq   #0,d1                       | a shotgun's blast: row by the facing it was fired on
    move.b  1(a1),d1
    lea     FaceRow(pc),a0
    moveq   #0,d0
    move.b  (a0,d1.w),d0
    mulu    #6,d0
    moveq   #0,d2
    move.b  FaceFlip-FaceRow(a0,d1.w),d2
    moveq   #12,d1
    sub.w   P_T(a1),d1
    lsr.w   #1,d1
    add.w   d1,d0
    lsl.w   #2,d0
    addi.w  #T_BLAST,d0
    ori.w   #PAL_BLAST<<8,d2
22: cmp.w   P_DRAWN(a1),d0
    beq   4f
    move.w  d0,P_DRAWN(a1)
    move.w  d0,d1
    move.w  d7,d0
    bsr     Tiles2
4:  move.w  P_X(a1),d1
    subi.w  #16,d1
    move.w  P_Y(a1),d2
    subi.w  #16,d2
    move.w  d7,d0
    moveq   #2,d3
    bsr     Put2
5:  lea     P_SIZE(a1),a1
    addq.w  #2,d7
    dbra    d6,1b
    rts
