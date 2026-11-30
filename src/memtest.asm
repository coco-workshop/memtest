; ===========================================================================
;  CoCo 3 Graphical Memory Tester  -  128K / 512K / 1MB ... 2MB ... 8MB
;  320x200 16-colour GIME graphics mode
;
;  Memory expansion support:
;    128K / 512K : stock GIME, 6-bit MMU pages
;    1MB - 2MB   : Disto-style boards, MMU register bits 7:6 select 512K bank
;    up to 8MB   : NoCan3-style boards, $FF9B bits 5:4 = page bits 9:8,
;                  latched on the next write to an MMU register
;  Video always stays in bank 0 ($FF9B bits 3:0 = 0).
;
;  Tests per pass:
;    1. Address uniqueness : signature written to every 8K block, then
;                            verified (finds MMU/bank/address-line aliasing)
;    2. March 00/FF        : up(w0) up(r0,w1) down(r1,w0) up(r0)
;    3. March 55/AA        : same with checkerboard data
;    4. Address data       : each word = own address xor block key, + inverse
;  Screen blocks $30-$33 are tested by saving to a known-good block first.
;  Program blocks $38-$39 are in use and marked SYS (not tested).
; ===========================================================================

INIT0   EQU     $FF90
INIT1   EQU     $FF91
IRQEN   EQU     $FF92
FIRQEN  EQU     $FF93
VMODE   EQU     $FF98
VRES    EQU     $FF99
BORDER  EQU     $FF9A
XBANK   EQU     $FF9B
VSCROL  EQU     $FF9C
VOFFH   EQU     $FF9D
VOFFL   EQU     $FF9E
HOFF    EQU     $FF9F
MMU     EQU     $FFA0
PAL     EQU     $FFB0

WIN     EQU     $4000           ; slot 2: block under test
SPWIN   EQU     $6000           ; slot 3: spare / save area
SCREEN  EQU     $8000           ; slots 4-7: physical $60000-$67FFF
SCRBLK  EQU     $30
STACK   EQU     $3F00

MAPY    EQU     26              ; block map top
MAPX    EQU     16              ; block map left (bytes) = 32 pixels

; palette indices
C_BLK   EQU     0
C_TBAR  EQU     1
C_WHT   EQU     2
C_YEL   EQU     3
C_GRN   EQU     4
C_RED   EQU     5
C_CYN   EQU     6
C_DGRY  EQU     7
C_LGRY  EQU     8
C_ORN   EQU     9

; block status
ST_ABS  EQU     0
ST_UNT  EQU     1
ST_OK   EQU     2
ST_BAD  EQU     3
ST_SYS  EQU     4

; status line rows
Y_INFO  EQU     15
Y_LEG   EQU     142
Y_PASS  EQU     153
Y_BLK   EQU     163
Y_ERR   EQU     173
Y_HELP  EQU     187
ROWP    EQU     7               ; map row pitch (pixels)

; key codes = row*8 + column + 1
K_S     EQU     20
K_P     EQU     17
K_UP    EQU     28
K_DN    EQU     29
K_LT    EQU     30
K_RT    EQU     31
K_SP    EQU     32
K_ENT   EQU     49
K_BRK   EQU     51

; menu options (index into OPTS)
NOPTS   EQU     12
O_SPD   EQU     0
O_NAT   EQU     1
O_PAS   EQU     2
O_ERL   EQU     3
O_MEM   EQU     4
O_SB    EQU     5
O_EB    EQU     6
O_T1    EQU     7
O_T2    EQU     8
O_T3    EQU     9
O_T4    EQU     10
O_T5    EQU     11

        ORG     $0E00

START   ORCC    #$50            ; no interrupts, ever
        LDS     #STACK
        CLRA
        TFR     A,DP
        STA     IRQEN
        STA     FIRQEN
        LDA     #$4C            ; CoCo3 mode, MMU on, $FExx const, no GIME irq
        STA     INIT0
        CLR     INIT1           ; task 0
        CLR     XBANK
        LDX     #MMU
        LDU     #MMUTAB
        LDB     #16
ST1     LDA     ,U+
        STA     ,X+
        DECB
        BNE     ST1
        STA     $FFDF           ; all-RAM map
        LDX     #PAL
        LDU     #PALTAB
        LDB     #16
ST2     LDA     ,U+
        STA     ,X+
        DECB
        BNE     ST2
; detect 6309: $10 $43 is COMD on a 6309, COMA on a 6809
        CLR     IS6309
        LDD     #$FFFF
        FCB     $10,$43
        CMPB    #$FF
        BEQ     ST3
        INC     IS6309
ST3     JSR     GZDET
        JSR     REVDET
        JSR     DETECT
        LDA     #$80            ; graphics, 1 line/row
        STA     VMODE
        LDA     #$3E            ; 200 lines, 160 bytes/row, 16 colours
        STA     VRES
        CLR     BORDER
        CLR     VSCROL
        LDA     #$C0            ; screen at physical $60000
        STA     VOFFH
        CLR     VOFFL
        CLR     HOFF
; default options
        LDX     #DEFOPT
        LDU     #OPTS
        LDB     #NOPTS
ST4     LDA     ,X+
        STA     ,U+
        DECB
        BNE     ST4
        LDX     #OMAXT
        LDU     #OMAX
        LDB     #NOPTS
ST5     LDA     ,X+
        STA     ,U+
        DECB
        BNE     ST5
        LDD     #128            ; detected size in K for the menu
        TST     DETM128
        BNE     ST6
        LDA     DETBNK
        LDB     #64
        MUL
        LSLB
        ROLA
        LSLB
        ROLA
        LSLB
        ROLA
ST6     STD     DETKB
        JSR     APPLYSZ
        CLR     LASTK
        CLR     MSEL

; ===========================================================================
; MENU
; ===========================================================================
MENU    LDS     #STACK
        CLR     QUIET
        CLR     XBANK
        LDA     #$3A
        STA     MMU+2
        LDA     #$3B
        STA     MMU+3
        JSR     SETSPD
        JSR     CLS
        JSR     TITLE
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDD     #2*256+16
        STD     TCOL
        LDU     #S_RAM
        JSR     PRSTR
        LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        LDD     DETKB
        JSR     PRDECL
        LDA     #'K
        JSR     PRCHR
        LDA     #32
        JSR     PRCHR
        JSR     PRCHR
        JSR     BOARDNM
        JSR     PRSTR
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDD     #2*256+26
        STD     TCOL
        LDU     #S_CPU
        JSR     PRSTR
        LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        LDU     #S_6809
        TST     IS6309
        BEQ     MN1
        LDU     #S_6309
MN1     JSR     PRSTR
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDU     #S_GIME
        JSR     PRSTR
        LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        JSR     GIMENM
        JSR     PRSTR
        JSR     SHOWMHZ
; raw GIME timer counts (diagnostic): events in 8 fields at N=100 / N=200
        LDD     #C_DGRY*256+C_BLK
        JSR     SETCOL
        LDD     #2*256+34
        STD     TCOL
        LDU     #S_TMR
        JSR     PRSTR
        LDD     CNTR
        JSR     PRDECL
        LDA     #'/
        JSR     PRCHR
        LDD     CNTR2
        JSR     PRDECL
        LDU     #S_TMR2
        JSR     PRSTR
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDD     #1*256+175
        STD     TCOL
        LDU     #S_MH1
        JSR     PRSTR
        LDD     #1*256+186
        STD     TCOL
        LDU     #S_DET
        JSR     PRSTR
        LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
; one symbol per bank: + answered, - no answer, 1-7 partly.
; 4 banks unless memory above 2MB was found, then all 16
        LDA     #3
        LDB     DETBNK
        CMPB    #4
        BLS     MND0
        LDA     #15
MND0    STA     TMPN
        LDX     #DETTAB
        CLRB
MND1    LDA     B,X
        CMPA    #8
        BNE     MND2
        LDA     #'+
        BRA     MND4
MND2    TSTA
        BNE     MND3
        LDA     #'-
        BRA     MND4
MND3    ADDA    #'0
MND4    JSR     PRCHR
        INCB
        CMPB    TMPN
        BLS     MND1
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDU     #S_DKEY
        JSR     PRSTR
; option maxima
        LDA     #1
        ADDA    ISGZ
        STA     OMAX+O_SPD
        LDA     IS6309
        STA     OMAX+O_NAT
        BNE     MN0
        LDX     #V_NA
        STX     ITEMS+O_NAT*6+2
MN0
        JSR     DRAWALL
MNLP    JSR     WAITKEY
        CMPA    #K_UP
        BNE     MN2
        LDA     MSEL
        BNE     MNU1
        LDA     #NOPTS
MNU1    DECA
        BRA     MNSEL
MN2     CMPA    #K_DN
        BNE     MN3
        LDA     MSEL
        INCA
        CMPA    #NOPTS
        BLO     MNSEL
        CLRA
MNSEL   LDB     MSEL
        STA     MSEL
        TFR     B,A
        JSR     DRAWITM         ; un-highlight old
        LDA     MSEL
        JSR     DRAWITM
        BRA     MNLP
MN3     CMPA    #K_LT
        BNE     MN4
        LDX     #OPTS
        LDB     MSEL
        LDA     B,X
        BEQ     MNLP
        DECA
        BRA     MNSET
MN4     CMPA    #K_RT
        BNE     MN5
        LDX     #OPTS
        LDB     MSEL
        LDA     B,X
        LDX     #OMAX
        CMPA    B,X
        BHS     MNLP
        INCA
MNSET   LDX     #OPTS
        LDB     MSEL
        STA     B,X
        CMPB    #O_MEM
        BNE     MNS2
        JSR     APPLYSZ
MNS2
; keep first bank <= last bank
        LDA     OPTS+O_SB
        CMPA    OPTS+O_EB
        BLS     MNS1
        LDB     MSEL
        CMPB    #O_SB
        BNE     MNS0
        STA     OPTS+O_EB       ; moved first past last: drag last along
        BRA     MNS1
MNS0    LDA     OPTS+O_EB
        STA     OPTS+O_SB
MNS1    JSR     SETSPD
        JSR     SHOWMHZ
        JSR     DRAWALL
        LBRA     MNLP
MN5     CMPA    #K_ENT
        LBNE     MNLP
        JMP     RUN

; DRAWALL - draw all menu items.  DRAWITM - item A
DRAWALL CLRA
DA1     JSR     DRAWITM
        INCA
        CMPA    #NOPTS
        BLO     DA1
        RTS

DRAWITM PSHS    D,X,U
        STA     TMPN
        LDB     #11
        MUL
        ADDB    #42
        STB     TROW
        LDA     #2
        STA     TCOL
        LDA     TMPN
        CMPA    MSEL
        BNE     DI1
        LDD     #C_BLK*256+C_YEL
        BRA     DI2
DI1     LDD     #C_LGRY*256+C_BLK
DI2     JSR     SETCOL
        LDA     TMPN
        LDB     #6
        MUL
        ADDD    #ITEMS
        TFR     D,X
        LDU     ,X              ; label
        JSR     PRSTR
        LDA     #20
        STA     TCOL
        LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        LDU     #OPTS
        LDB     TMPN
        LDB     B,U             ; value
        LDU     2,X             ; name table or 0
        BEQ     DI3
        LSLB
        LDU     B,U
        JSR     PRSTR
        PULS    D,X,U,PC
DI3     TFR     B,A
        JSR     PRNIB
        LDU     #S_PAD
        JSR     PRSTR
        PULS    D,X,U,PC

; ===========================================================================
; RUN - start a test run with the current options
; ===========================================================================
RUN     LDS     #STACK
        LDA     OPTS+O_SB
        LDB     #64
        MUL
        STD     STARTBLK
        LDA     OPTS+O_EB
        INCA
        LDB     #64
        MUL
        CMPD    NBLKS
        BLS     RN1
        LDD     NBLKS
RN1     STD     ENDBLK
        LDA     OPTS+O_T2
        ORA     OPTS+O_T3
        ORA     OPTS+O_T4
        STA     ANYDATA
        LDX     #PASTAB
        LDB     OPTS+O_PAS
        LSLB
        LDD     B,X
        STD     PASLIM
        LDX     #ERLTAB
        LDB     OPTS+O_ERL
        LSLB
        LDD     B,X
        STD     ERRLIM
        LDD     #0
        STD     PASS
        STD     ERRCNT
        STD     BADBLK
        CLR     QUIET
        LDX     #ALIASF
RN2     CLR     ,X+
        CMPX    #ALIASF+1024
        BLO     RN2
        JSR     CLS
        JSR     INITST
        JSR     DRAWUI
        LDU     #SS_RUN
        LDA     #C_GRN
        JSR     SHOWST

PASSLP  LDD     PASS
        ADDD    #1
        STD     PASS
        JSR     SHOWPASS
        LDU     #TN_ALI
        JSR     SHOWTN
        LDX     #ALCHK
        JSR     FORNORM
        TST     OPTS+O_T1
        BEQ     PL1
        LDU     #TN_UNQ
        JSR     SHOWTN
        LDX     #UQWR
        JSR     FORNORM
        LDX     #UQVF
        JSR     FORNORM
PL1     TST     ANYDATA
        BEQ     PL2
        LDX     #TSTBLK
        JSR     FORNORM
        TST     OPTS+O_T5
        BEQ     PL2
        JSR     TSTSCR
PL2     LDD     PASLIM
        BEQ     PASSLP          ; continuous
        CMPD    PASS
        BHI     PASSLP
; run finished
        LDU     #SS_DONE
        LDA     #C_GRN
        LDX     ERRCNT
        BEQ     PL3
        LDA     #C_RED
PL3     JSR     SHOWST
PL4     JSR     WAITKEY
        CMPA    #K_BRK
        BEQ     PL5
        CMPA    #K_ENT
        BEQ     PL5
        CMPA    #K_SP
        BNE     PL4
        JMP     RUN             ; SPACE = run again
PL5     JMP     MENU

; ---------------------------------------------------------------------------
; POLL - check keys during a run (SPACE pause, BREAK menu, S speed)
; ---------------------------------------------------------------------------
POLL    TST     QUIET
        BNE     PLX
        JSR     INKEY
        BEQ     PLX
        CMPA    #K_BRK
        BEQ     GOMENU
        CMPA    #K_S
        BEQ     NXTSPD
        CMPA    #K_SP
        BEQ     PAUSE
        CMPA    #K_P
        BEQ     PAUSE
PLX     RTS
GOMENU  JMP     MENU

NXTSPD  LDA     OPTS+O_SPD
        INCA
        CMPA    OMAX+O_SPD
        BLS     NS1
        CLRA
NS1     STA     OPTS+O_SPD
        JSR     SETSPD
        JMP     SHOWSPD

PAUSE   LDU     #SS_PAU
        LDA     #C_YEL
WAITST  JSR     SHOWST          ; show state, then wait for SPACE/BREAK/S
PA1     JSR     WAITKEY
        CMPA    #K_BRK
        BEQ     GOMENU
        CMPA    #K_S
        BNE     PA2
        JSR     NXTSPD
        BRA     PA1
PA2     CMPA    #K_SP
        BEQ     PA3
        CMPA    #K_P
        BNE     PA1
PA3     LDU     #SS_RUN
        LDA     #C_GRN
        JMP     SHOWST

; SETSPD - apply speed: 0 normal 0.89, 1 fast 1.79, 2 GIME-Z turbo 2.86 MHz
; ($5A written to $FFD9 selects GIME-Z turbo; a stock GIME just runs fast)
; plus optional 6309 native mode
SETSPD  LDA     OPTS+O_SPD
        BNE     SS1
        STA     $FFD8           ; 0.89 MHz
        BRA     SS2
SS1     CLRB
        CMPA    #2
        BNE     SS1A
        LDB     #$5A
SS1A    STB     $FFD9           ; 1.79 MHz, or 2.86 MHz on GIME-Z if $5A
SS2     TST     IS6309
        BEQ     SSX
        TST     OPTS+O_NAT
        BNE     SS3
        FCB     $11,$3D,$00     ; LDMD #0 (6809 emulation mode)
        RTS
SS3     FCB     $11,$3D,$01     ; LDMD #1 (6309 native mode)
SSX     RTS

; ---------------------------------------------------------------------------
; Clock measurement: count a 13-cycle loop over one video field, timed by
; the PIA0 CB1 field-sync flag ($FF03 bit 7, cleared by reading $FF02).
; Needs no interrupts. X = count (0 if no field sync seen).
;   0.89 MHz ~1147, 1.79 MHz ~2295, 2.86 MHz ~3670  (60 Hz)
; ---------------------------------------------------------------------------
MEASURE LDA     $FF02
        LDX     #0
MS1     LEAX    1,X
        BEQ     MSX             ; timeout - no field sync
        LDA     $FF03
        BPL     MS1
        LDA     $FF02
        LDX     #0
MS2     LEAX    1,X             ; 5
        LDA     $FF03           ; 5
        BPL     MS2             ; 3
MSX     RTS

; GZDET - GIME-Z present if writing $5A to $FFD9 runs >1.25x faster than fast
GZDET   CLR     ISGZ
        CLRA
        STA     $FFD9
        JSR     MEASURE
        STX     CNTF
        LDA     #$5A
        STA     $FFD9
        JSR     MEASURE
        STX     CNTT
        CLRA
        STA     $FFD9
        LDD     CNTF
        BEQ     GZX
        LSRA
        RORB
        LSRA
        RORB
        ADDD    CNTF            ; 1.25 x fast count
        CMPD    CNTT
        BHS     GZX
        INC     ISGZ
GZX     RTS

; GIMENM - U = GIME type string: GIME86 / GIME87 by timer behaviour,
; with -XYZ appended when turbo works (FPGA replacement, not an original)
GIMENM  LDX     #GNTAB
        LDA     GREV
        CMPA    #86
        BEQ     GN1
        LEAX    2,X
        CMPA    #87
        BEQ     GN1
        LEAX    2,X
GN1     TST     ISGZ
        BEQ     GN2
        LEAX    6,X
GN2     LDU     ,X
        RTS

; REVDET - tell a 1986 GIME from a 1987 GIME.
; Timer value N runs N+k ticks: k=2 on an '86 GIME, k=1 on an '87.
; Count timer events over 8 video fields at N=100 (c1) and N=200 (c2):
;   c1 = 8F/(100+k), c2 = 8F/(200+k)  ->  k = (200*c2 - 100*c1)/(c1 - c2)
; Only GIME-made timing is involved (timer and field), so the CPU clock
; does not matter - important on FPGA GIMEs whose CPU clock is not
; exactly half the timer clock.  Decide k > 1.5:
;   '86  if  403*c2 > 203*c1
; Periods are >= 101 ticks (~50 CPU cycles), well above the poll loop.
; CPU IRQ stays masked in CC; reading $FF92 acknowledges the timer flag.
REVDET  CLR     GREV
        LDD     CNTF
        LBEQ    RVX             ; no field sync - can't measure
        CLRA
        STA     $FFD9           ; fast
        LDA     #$20
        STA     INIT1           ; timer source 279 ns, task 0
        STA     IRQEN           ; timer IRQ enable (CPU masks it)
        LDA     #$6C
        STA     INIT0           ; $4C + GIME IRQ enable
        LDD     #100
        JSR     TCOUNT
        STX     CNTR
        LDD     #200
        JSR     TCOUNT
        STX     CNTR2
        CLR     $FF94           ; stop timer
        CLR     $FF95
        CLR     IRQEN
        LDA     #$4C
        STA     INIT0
        CLR     INIT1
        LDA     $FF92
        LDX     CNTR2           ; T24 = 403 * c2
        LDY     #403
        JSR     MULADD
        LDD     ACC24
        STD     T24
        LDA     ACC24+2
        STA     T24+2
        LDX     CNTR            ; ACC24 = 203 * c1
        LDY     #203
        JSR     MULADD
        LDA     T24
        CMPA    ACC24
        BHI     RV86
        BLO     RV87
        LDD     T24+1
        CMPD    ACC24+1
        BHI     RV86
RV87    LDA     #87
        BRA     RV5
RV86    LDA     #86
RV5     STA     GREV
RVX     RTS

; TCOUNT - D = timer value. X = timer events counted over 8 video fields
TCOUNT  STA     $FF94
        STB     $FF95
        LDA     $FF02
TKW     LDA     $FF03           ; wait for field sync
        BPL     TKW
        LDA     $FF02
        LDA     $FF92
        LDA     #8
        STA     FLDS
        LDX     #0
TK2     LDA     $FF92           ; read + acknowledge
        ANDA    #$20
        BEQ     TK3
        LEAX    1,X
TK3     LDA     $FF03
        BPL     TK2
        LDA     $FF02
        DEC     FLDS
        BNE     TK2
        RTS

; MULADD - ACC24 = X * Y (24-bit, by repeated addition; Y > 0)
MULADD  CLR     ACC24
        CLR     ACC24+1
        CLR     ACC24+2
MA1     TFR     X,D
        ADDD    ACC24+1
        STD     ACC24+1
        BCC     MA2
        INC     ACC24
MA2     LEAY    -1,Y
        BNE     MA1
        RTS

; SHOWMHZ - measure current clock and show it on the menu CPU line
SHOWMHZ LDD     #C_YEL*256+C_BLK
        JSR     SETCOL
        LDD     #31*256+26
        STD     TCOL
; PRMHZ - measure the real clock (in 6809 mode) and print it as d.ddMHZ
PRMHZ   TST     IS6309
        BEQ     PZ1
        FCB     $11,$3D,$00     ; LDMD #0 while measuring
PZ1     JSR     MEASURE
        PSHS    X
        JSR     SETSPD          ; restore native mode if selected
        PULS    D
        CMPD    #0
        BNE     MZ1
        LDU     #S_MZUNK
        JMP     PRSTR
; GIME fields: 263 lines NTSC, 313 lines PAL, 228 ticks (2 CPU cycles at
; 1.79 MHz) per line.  hundredths of MHz = count * 13 * field rate / 10000
;   NTSC: count * 0.0776 ~= (count*5 - count/32) / 64
;   PAL : scale count by 263/313 first, ~= count - count*5/32 - count/256
MZ1     LDX     CNTF
        CMPX    #2500
        BLO     MZ1B
        PSHS    D               ; PAL: count -= (count/32)*5
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        PSHS    D
        LSLB
        ROLA
        LSLB
        ROLA
        ADDD    ,S++
        PSHS    D
        LDD     2,S
        SUBD    ,S++            ; r = count - (count/32)*5
        PSHS    D
        LDB     2,S             ; count/256
        CLRA
        PSHS    D
        LDD     2,S
        SUBD    ,S++            ; r - count/256  (total ~ count*263/313)
        LEAS    4,S
MZ1B    PSHS    D               ; t = count/32
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        PSHS    D
        LDD     2,S             ; count*5
        LSLB
        ROLA
        LSLB
        ROLA
        ADDD    2,S
        SUBD    ,S++            ; - count/32
        LEAS    2,S
        ADDD    #32             ; round to nearest
        LSRA                    ; / 64
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        LDX     #MZTAB
MZ2     CLR     DIGIT
MZ3     CMPD    ,X
        BLO     MZ4
        SUBD    ,X
        INC     DIGIT
        BRA     MZ3
MZ4     PSHS    D
        LDA     DIGIT
        CMPA    #9
        BLS     MZ5
        LDA     #9
MZ5     ADDA    #'0
        JSR     PRCHR
        CMPX    #MZTAB
        BNE     MZ6
        LDA     #'.
        JSR     PRCHR
MZ6     PULS    D
        LEAX    2,X
        CMPX    #MZTAB+6
        BLO     MZ2
        LDU     #S_MHZ
        JMP     PRSTR

; ---------------------------------------------------------------------------
; Keyboard
; ---------------------------------------------------------------------------
; KEYSCAN - A = code of a pressed key (row*8+col+1) or 0. SHIFT/ALT/CTRL ignored
KEYSCAN PSHS    B
        LDB     #$FE
        CLR     KCOL
KS1     STB     $FF02
        LDA     $FF00
        COMA
        ANDA    #$7F
        PSHS    A
        LDA     KCOL
        CMPA    #3
        BEQ     KSM
        CMPA    #4
        BEQ     KSM
        CMPA    #7
        BNE     KSN
KSM     LDA     ,S
        ANDA    #$3F
        STA     ,S
KSN     PULS    A
        TSTA
        BNE     KSF
        INC     KCOL
        COMB
        LSLB
        COMB
        LDA     KCOL
        CMPA    #8
        BLO     KS1
        LDA     #$FF
        STA     $FF02
        CLRA
        PULS    B,PC
KSF     CLR     KROW
KSF1    LSRA
        BCS     KSF2
        INC     KROW
        BRA     KSF1
KSF2    LDA     #$FF
        STA     $FF02
        LDA     KROW
        LSLA
        LSLA
        LSLA
        ADDA    KCOL
        INCA
        PULS    B,PC

; INKEY - A = newly pressed key or 0 (Z set)
INKEY   JSR     KEYSCAN
        CMPA    LASTK
        BEQ     IK0
        STA     LASTK
        JSR     DELAY           ; debounce
        TSTA
        RTS
IK0     CLRA
        RTS

WAITKEY JSR     INKEY
        BEQ     WAITKEY
        RTS

DELAY   PSHS    X
        LDX     #1500
DL1     LEAX    -1,X
        BNE     DL1
        PULS    X,PC

; ---------------------------------------------------------------------------
; DETECT - count 512K banks that respond uniquely, check 128K machine
; ---------------------------------------------------------------------------
DETECT  LDX     #DETTAB
        LDB     #16
DT0     CLR     ,X+
        DECB
        BNE     DT0
; phase A: banks 0-3 with MMU bits 7:6 only ($FF9B stays 0), as on
; Disto/Boomerang 2MB boards
        LDA     #3
        JSR     DETPASS
        CMPA    #4
        LBLO     DT3
; phase B: all four found - probe NoCan3-style banks 4-15 via $FF9B
        LDA     #15
        JSR     DETPASS
        CMPA    #4
        LBHS     DT3
        LDX     #DETTAB         ; phase B upset banks 0-3: redo phase A
        LDB     #16
DT0A    CLR     ,X+
        DECB
        BNE     DT0A
        LDA     #3
        JSR     DETPASS
        LBRA     DT3

; DETPASS - A = top bank.  Write 8 tags into the first block of banks
; top..0 (highest first, so aliases get overwritten by the real bank),
; read back 0..top into DETTAB, return A = banks from 0 with >= 5 of 8.
DETPASS STA     TOPB
DT1     STA     TMP
        LDB     #64
        MUL
        JSR     MAPWIN
        LDB     TMP
        LSLB
        LSLB
        LSLB
        STB     TMPB            ; bank*8
        LDX     #WIN
        CLRA
DT1A    STA     TMPN
        LDB     TMPB
        ADDB    TMPN
        EORB    #$5A
        STB     ,X              ; 8 tags spread over the block
        LEAX    $401,X
        INCA
        CMPA    #8
        BLO     DT1A
        LDA     TMP
        DECA
        BPL     DT1
        CLRA
DT2     STA     TMP
        LDB     #64
        MUL
        JSR     MAPWIN
        LDB     TMP
        LSLB
        LSLB
        LSLB
        STB     TMPB
        CLR     DCNT
        LDX     #WIN
        CLRA
DT2A    STA     TMPN
        LDB     TMPB
        ADDB    TMPN
        EORB    #$5A
        CMPB    ,X
        BNE     DT2B
        INC     DCNT
DT2B    LEAX    $401,X
        LDA     TMPN
        INCA
        CMPA    #8
        BLO     DT2A
        LDX     #DETTAB
        LDB     TMP
        LDA     DCNT
        STA     B,X             ; tags found (0-8) for this bank
        LDA     TMP
        CMPA    TOPB
        BHS     DT2C
        INCA
        BRA     DT2
DT2C    CLRA                    ; count the run from bank 0
        LDX     #DETTAB
DT3A    LDB     A,X
        CMPB    #5              ; majority: one bad cell can't hide a bank
        BLO     DT3B
        INCA
        CMPA    TOPB
        BLS     DT3A
DT3B    RTS

DT3     TSTA
        BNE     DT4
        LDA     #1
DT4     STA     DETBNK
        CLR     DETM128
        CMPA    #1
        BNE     DT5
        LDD     #$00
        JSR     MAPWIN
        LDD     #$1234
        STD     WIN
        LDD     #SCRBLK
        JSR     MAPWIN
        LDD     #$5678
        STD     WIN
        LDD     #$00
        JSR     MAPWIN
        LDD     WIN
        CMPD    #$5678
        BNE     DT5
        INC     DETM128
DT5     LDD     #$3A
        JMP     MAPWIN

; APPLYSZ - set NBANKS/NBLKS/KBYTES/MEM128 from the memory-size option
; (AUTO = detected) and reset the bank range to the whole memory
APPLYSZ LDA     OPTS+O_MEM
        BNE     AS1
        LDA     DETBNK
        LDB     DETM128
        BRA     AS2
AS1     LDX     #SZBANK
        LDB     A,X
        CMPA    #1
        BEQ     AS1A
        TFR     B,A
        CLRB
        BRA     AS2
AS1A    TFR     B,A
        LDB     #1
AS2     STA     NBANKS
        STB     MEM128
        LDB     #64
        MUL
        STD     NBLKS
        LSLB
        ROLA
        LSLB
        ROLA
        LSLB
        ROLA
        STD     KBYTES
        TST     MEM128
        BEQ     AS3
        LDD     #128
        STD     KBYTES
AS3     LDA     NBANKS
        DECA
        STA     OMAX+O_SB
        STA     OMAX+O_EB
        STA     OPTS+O_EB
        CLR     OPTS+O_SB
        RTS

; ---------------------------------------------------------------------------
; MAPWIN / MAPSPR - map physical 8K block D (0-1023) into slot 2 / slot 3
; ---------------------------------------------------------------------------
MAPWIN  PSHS    D
        ANDA    #3
        LSLA
        LSLA
        LSLA
        LSLA
        STA     XBANK           ; page bits 9:8 (video bank bits stay 0)
        STB     MMU+2           ; page bits 7:0, latches XBANK bits
        CLR     XBANK
        PULS    D,PC
MAPSPR  PSHS    D
        ANDA    #3
        LSLA
        LSLA
        LSLA
        LSLA
        STA     XBANK
        STB     MMU+3
        CLR     XBANK
        PULS    D,PC

; ---------------------------------------------------------------------------
; CLASS - D=block -> CLS: 0 absent, 1 normal, 2 screen, 3 system. D kept.
; ---------------------------------------------------------------------------
CLASS   PSHS    D
        CMPD    NBLKS
        BHS     CLABS
        CMPD    STARTBLK
        BLO     CLABS
        CMPD    ENDBLK
        BHS     CLABS
        CMPD    #SCRBLK
        BLO     CLLOW
        CMPD    #SCRBLK+4
        BLO     CLSCR
        CMPD    #$38
        BLO     CLNRM
        CMPD    #$3A
        BLO     CLSYS
CLNRM   PSHS    X
        LDX     #ALIASF
        LDD     2,S
        LDA     D,X
        PULS    X
        TSTA
        BNE     CLABS           ; folds onto program/screen RAM - skip it
        LDA     #1
        BRA     CLX
CLLOW   TST     MEM128
        BEQ     CLNRM
CLABS   CLRA
        BRA     CLX
CLSCR   LDA     #2
        BRA     CLX
CLSYS   LDA     #3
CLX     STA     CLSV
        PULS    D,PC

; ---------------------------------------------------------------------------
; FORNORM - call routine X with D=block for every normal block
; ---------------------------------------------------------------------------
FORNORM STX     RPTR
        LDD     STARTBLK
FN1     STD     CURBLK
        JSR     POLL
        LDD     CURBLK
        JSR     CLASS
        LDA     CLSV
        CMPA    #1
        BNE     FN2
        LDD     CURBLK
        LDX     RPTR
        JSR     ,X
FN2     LDD     CURBLK
        ADDD    #1
        CMPD    ENDBLK
        BLO     FN1
        RTS

; ---------------------------------------------------------------------------
; Test 1: address uniqueness
; ---------------------------------------------------------------------------
; ALCHK - make sure block D is not an alias of a program or screen block
; (possible when a larger size is forced).  Writes the complement of the
; reserved block's byte into the block under test and checks whether the
; reserved block changed.  Original bytes are restored either way.
ALCHK   JSR     MAPWIN
        LDU     #RSVTAB
AC1     LDD     ,U++
        CMPD    #$FFFF
        BEQ     ACX
        LDX     ,U++
        JSR     MAPSPR
        LEAY    WIN,X
        LDB     ,Y              ; block under test
        LDA     $2000,Y         ; reserved block, same offset
        COMA
        STA     ,Y
        CMPA    $2000,Y
        PSHS    CC
        STB     ,Y              ; restore
        PULS    CC
        BNE     AC1
        LDX     #ALIASF         ; alias found
        LDD     CURBLK
        LEAX    D,X
        LDA     #1
        STA     ,X
        LDD     #$3B
        JSR     MAPSPR
        LDA     $2000,Y         ; reserved byte (restored), expected unchanged
        STA     EXPW
        COMA
        TFR     A,B
        TFR     Y,X
        PSHS    D,X
        JSR     MARKBAD
        PULS    D,X
        JMP     BLKERR
ACX     LDD     #$3B
        JMP     MAPSPR

UQWR    JSR     MAPWIN
        STD     WIN
        STD     WIN+$1FFC
        COMA
        COMB
        STD     WIN+2
        STD     WIN+$1FFE
        RTS

UQVF    JSR     MAPWIN
        STD     EXPW
        LDX     #WIN
        CMPD    ,X
        BNE     UQF
        LDX     #WIN+$1FFC
        CMPD    ,X
        BNE     UQF
        COMA
        COMB
        STD     EXPW
        LDX     #WIN+2
        CMPD    ,X
        BNE     UQF
        LDX     #WIN+$1FFE
        CMPD    ,X
        BNE     UQF
        TST     ANYDATA
        BNE     UQOK
        JMP     MARKOK
UQOK    RTS
UQF     LDD     ,X
        CMPX    #WIN+2          ; only the plain signature words name a block
        BEQ     UQF2
        CMPX    #WIN+$1FFE
        BEQ     UQF2
        CMPD    NBLKS
        BHS     UQF2
        CMPD    CURBLK
        BEQ     UQF2
        PSHS    D
        COMA
        COMB
        CMPD    2,X             ; complement there too = another block's signature
        PULS    D
        BNE     UQF2
; block D's signature landed here: D is an alias of this block.  Blame D.
        STD     ALBLK
        LDX     #ALIASF
        LEAX    D,X
        LDA     #1
        STA     ,X              ; skip D from now on
        LDD     CURBLK
        STD     EXPW            ; expected this block's own number
        PSHS    D
        LDD     ALBLK
        STD     CURBLK
        JSR     MARKBAD
        LDX     #WIN
        LDD     ALBLK
        JSR     BLKERR          ; address reported in the aliasing block
        PULS    D
        STD     CURBLK
        RTS
UQF2    PSHS    D,X
        JSR     MARKBAD
        PULS    D,X
        JMP     BLKERR

; ---------------------------------------------------------------------------
; Per-block tests (block D, normal)
; ---------------------------------------------------------------------------
TSTBLK  JSR     MAPWIN
        LDA     #C_YEL
        STA     CELLC
        LDD     CURBLK
        JSR     DRAWCELL
        JSR     SHOWBLK
        JSR     TSTCORE
        BCS     TBF
        JMP     MARKOK
TBF     PSHS    D,X
        JSR     MARKBAD
        PULS    D,X
        JMP     BLKERR

; TSTCORE - run data tests on block at WIN. C=1 on failure with
; X=failing word address, D=word read, EXPW=word expected
TSTCORE LDD     CURBLK
        STB     KEYA
        EORA    #$A5
        STA     KEYB
        TST     OPTS+O_T2
        BEQ     TC1
        LDD     #$0000
        STD     PATW
        LDD     #$FFFF
        STD     INVW
        LDU     #TN_M00
        JSR     SHOWTN
        JSR     MARCH
        BCS     TCX
        JSR     POLL
TC1     TST     OPTS+O_T3
        BEQ     TC2
        LDD     #$5555
        STD     PATW
        LDD     #$AAAA
        STD     INVW
        LDU     #TN_M55
        JSR     SHOWTN
        JSR     MARCH
        BCS     TCX
        JSR     POLL
TC2     TST     OPTS+O_T4
        BEQ     TC3
        LDU     #TN_ADR
        JSR     SHOWTN
        JMP     ADDRT
TC3     ANDCC   #$FE
TCX     RTS

; MARCH: up(w P) up(r P,w ~P) down(r ~P,w P) up(r P)
MARCH   LDX     #WIN
        LDD     PATW
MF1     STD     ,X++
        STD     ,X++
        STD     ,X++
        STD     ,X++
        CMPX    #WIN+$2000
        BLO     MF1
        JSR     POLL
        LDX     #WIN
        LDY     INVW
MR1     LDD     ,X
        CMPD    PATW
        BNE     MERRP
        STY     ,X++
        CMPX    #WIN+$2000
        BLO     MR1
        JSR     POLL
        LDX     #WIN+$2000
        LDY     PATW
MD1     LDD     ,--X
        CMPD    INVW
        BNE     MERRI
        STY     ,X
        CMPX    #WIN
        BHI     MD1
        JSR     POLL
        LDX     #WIN
MR3     LDD     ,X
        CMPD    PATW
        BNE     MERRP
        LEAX    2,X
        CMPX    #WIN+$2000
        BLO     MR3
        ANDCC   #$FE
        RTS
MERRP   LDY     PATW
        BRA     MERR
MERRI   LDY     INVW
MERR    STY     EXPW
        ORCC    #1
        RTS

; ADDRT: word = address xor key, verify + write inverse, verify inverse
ADDRT   LDX     #WIN
AW1     TFR     X,D
        EORA    KEYA
        EORB    KEYB
        STD     ,X++
        CMPX    #WIN+$2000
        BLO     AW1
        JSR     POLL
        LDX     #WIN
AV1     TFR     X,D
        EORA    KEYA
        EORB    KEYB
        STD     EXPW
        CMPD    ,X
        BNE     AERR
        COMA
        COMB
        STD     ,X++
        CMPX    #WIN+$2000
        BLO     AV1
        JSR     POLL
        LDX     #WIN
AV2     TFR     X,D
        EORA    KEYA
        EORB    KEYB
        COMA
        COMB
        STD     EXPW
        CMPD    ,X
        BNE     AERR
        LEAX    2,X
        CMPX    #WIN+$2000
        BLO     AV2
        ANDCC   #$FE
        RTS
AERR    LDD     ,X
        ORCC    #1
        RTS

; ---------------------------------------------------------------------------
; TSTSCR - test the 4 screen blocks using a known-good spare block
; ---------------------------------------------------------------------------
TSTSCR  LDD     STARTBLK
        BEQ     TS0
        RTS
TS0
TS1     STD     SPARE
        JSR     CLASS
        LDA     CLSV
        CMPA    #1
        BNE     TS2
        LDX     #STAT
        LDD     SPARE
        LEAX    D,X
        LDA     ,X
        CMPA    #ST_OK
        BEQ     TSGO
TS2     LDD     SPARE
        ADDD    #1
        CMPD    NBLKS
        BLO     TS1
        RTS                     ; no good spare - skip
TSGO    LDU     #TN_SCR
        JSR     SHOWTN
        LDD     SPARE
        JSR     MAPSPR
        LDD     #SCRBLK
TS3     STD     CURBLK
        JSR     SHOWBLK
        LDA     #C_YEL
        STA     CELLC
        LDD     CURBLK
        JSR     DRAWCELL
        JSR     MAPWIN
        JSR     COPYWS          ; save screen block
        INC     QUIET
        JSR     TSTCORE
        PSHS    CC
        STX     FAILX
        STD     FAILD
        JSR     COPYSW          ; restore screen block
        CLR     QUIET
        PULS    CC
        BCC     TS4
        JSR     MARKBAD
        LDX     FAILX
        LDD     FAILD
        JSR     BLKERR
        BRA     TS5
TS4     JSR     MARKOK
TS5     LDD     CURBLK
        ADDD    #1
        CMPD    #SCRBLK+4
        BLO     TS3
        LDD     #$3B
        JSR     MAPSPR
        LDD     #$3A
        JMP     MAPWIN

COPYWS  LDX     #WIN
        LDY     #SPWIN
CW1     LDD     ,X++
        STD     ,Y++
        CMPX    #WIN+$2000
        BLO     CW1
        RTS
COPYSW  LDX     #SPWIN
        LDY     #WIN
CW2     LDD     ,X++
        STD     ,Y++
        CMPX    #SPWIN+$2000
        BLO     CW2
        RTS

; ---------------------------------------------------------------------------
; Block status
; ---------------------------------------------------------------------------
INITST  LDD     #0
IS1     STD     CURBLK
        JSR     CLASS
        LDB     CLSV
        LDX     #CLS2ST
        LDA     B,X
        PSHS    A
        LDX     #STAT
        LDD     CURBLK
        LEAX    D,X
        PULS    A
        STA     ,X
        JSR     STCOLOR
        LDD     CURBLK
        JSR     DRAWCELL
        LDD     CURBLK
        ADDD    #1
        CMPD    #1024
        BLO     IS1
        RTS

STCOLOR LDX     #STCOLT
        LDA     A,X
        STA     CELLC
        RTS

MARKOK  LDX     #STAT
        LDD     CURBLK
        LEAX    D,X
        LDA     ,X
        CMPA    #ST_BAD
        BEQ     MK1
        LDA     #ST_OK
        STA     ,X
MK1     JSR     STCOLOR
        LDD     CURBLK
        JMP     DRAWCELL

MARKBAD LDX     #STAT
        LDD     CURBLK
        LEAX    D,X
        LDA     ,X
        CMPA    #ST_BAD
        BEQ     MK1
        LDA     #ST_BAD
        STA     ,X
        LDD     BADBLK
        ADDD    #1
        STD     BADBLK
        JSR     SHOWCNT
        LDA     #ST_BAD
        BRA     MK1

; BLKERR - X=failing word address in window, D=read word, EXPW=expected
BLKERR  CMPA    EXPW
        BNE     BE1
        LEAX    1,X
        STB     ERRACT
        LDA     EXPW+1
        BRA     BE2
BE1     STA     ERRACT
        LDA     EXPW
BE2     STA     ERREXP
        TFR     X,D
        SUBD    #WIN
        STB     ERRADR+2
        ANDA    #$1F
        STA     TMP
        LDD     CURBLK
        PSHS    B
        ANDB    #7
        LSLB
        LSLB
        LSLB
        LSLB
        LSLB
        ORB     TMP
        STB     ERRADR+1
        PULS    B
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        STB     ERRADR
        LDD     ERRCNT
        ADDD    #1
        BCS     BE3
        STD     ERRCNT
BE3     LDA     #1
        STA     HAVEERR
        JSR     SHOWCNT
        JSR     SHOWLE
        LDD     ERRLIM
        BEQ     BE4
        CMPD    ERRCNT
        BHI     BE4
        LDD     #$FFFF          ; stop once, then keep going if resumed
        STD     ERRLIM
        LDU     #SS_STOP
        LDA     #C_RED
        JMP     WAITST
BE4     RTS

; ---------------------------------------------------------------------------
; Graphics
; ---------------------------------------------------------------------------
CLS     LDX     #SCREEN
        LDD     #0
CL1     STD     ,X++
        CMPX    #SCREEN+32000
        BLO     CL1
        RTS

; DRAWCELL - D=block, CELLC=colour. 3x6 pixel cell, 4x8 pitch
DRAWCELL PSHS   D,X,Y
        ANDB    #63
        LSLB
        STB     TMP
        LDD     ,S
        LSLB
        ROLA
        LSLB
        ROLA                    ; A = block >> 6 = bank row
        LDB     #ROWP*10
        MUL
        LSLB
        ROLA
        LSLB
        ROLA
        LSLB
        ROLA
        LSLB
        ROLA                    ; row * ROWP*160
        ADDD    #SCREEN+MAPY*160+MAPX
        ADDB    TMP
        ADCA    #0
        TFR     D,X
        LDA     CELLC
        LDB     #$11
        MUL
        TFR     B,A
        ANDB    #$F0
        LDY     #ROWP-2
DC1     STD     ,X
        LEAX    160,X
        LEAY    -1,Y
        BNE     DC1
        PULS    D,X,Y,PC

; SETCOL - A=foreground B=background, builds nibble->pixels table
SETCOL  STA     FGC
        STB     BGC
        PSHS    X
        LDX     #CTAB
        CLRB
SC1     LDA     BGC
        BITB    #8
        BEQ     SC2
        LDA     FGC
SC2     LSLA
        LSLA
        LSLA
        LSLA
        STA     TMPB
        LDA     BGC
        BITB    #4
        BEQ     SC3
        LDA     FGC
SC3     ORA     TMPB
        STA     ,X+
        LDA     BGC
        BITB    #2
        BEQ     SC4
        LDA     FGC
SC4     LSLA
        LSLA
        LSLA
        LSLA
        STA     TMPB
        LDA     BGC
        BITB    #1
        BEQ     SC5
        LDA     FGC
SC5     ORA     TMPB
        STA     ,X+
        INCB
        CMPB    #16
        BLO     SC1
        PULS    X,PC

; PRSTR - print zero-terminated string at U
PRSTR   LDA     ,U+
        BEQ     PRX
        BSR     PRCHR
        BRA     PRSTR
PRX     RTS

; PRCHR - A=char at TCOL (0-39), TROW (pixel line)
PRCHR   PSHS    D,X,Y,U
        SUBA    #32
        CMPA    #64
        BLO     PC0
        CLRA
PC0     LDB     #8
        MUL
        ADDD    #FONT
        TFR     D,U
        LDA     TROW
        LDB     #160
        MUL
        ADDD    #SCREEN
        TFR     D,X
        LDB     TCOL
        LSLB
        LSLB
        ABX
        LDY     #CTAB
        LDA     #8
        STA     TCNT
PC1     LDB     ,U+
        PSHS    B
        LSRB
        LSRB
        LSRB
        LSRB
        LSLB
        LDD     B,Y
        STD     ,X
        PULS    B
        ANDB    #$0F
        LSLB
        LDD     B,Y
        STD     2,X
        LEAX    160,X
        DEC     TCNT
        BNE     PC1
        INC     TCOL
        PULS    D,X,Y,U,PC

; PRHEX - A as 2 hex digits.  PRNIB - low nibble of A
PRHEX   PSHS    A
        LSRA
        LSRA
        LSRA
        LSRA
        BSR     PRNIB
        LDA     ,S
        BSR     PRNIB
        PULS    A,PC
PRNIB   PSHS    A
        ANDA    #$0F
        ADDA    #'0
        CMPA    #'9+1
        BLO     PN1
        ADDA    #7
PN1     BSR     PRCHR
        PULS    A,PC

; PRDEC - D as 5 digits, leading spaces
PRDECL  CLR     PADF            ; left-justified (no padding)
        BRA     PRD0
PRDEC   PSHS    A
        LDA     #1
        STA     PADF
        PULS    A
PRD0    PSHS    D,X
        LDX     #DECTAB
        CLR     LZFLG
PD1     CLR     DIGIT
PD2     CMPD    ,X
        BLO     PD3
        SUBD    ,X
        INC     DIGIT
        BRA     PD2
PD3     PSHS    D
        LDA     DIGIT
        BNE     PD4
        TST     LZFLG
        BNE     PD4
        CMPX    #DECTAB+8
        BEQ     PD4
        TST     PADF
        BEQ     PD6
        LDA     #32
        BRA     PD5
PD4     INC     LZFLG
        ADDA    #'0
PD5     JSR     PRCHR
PD6     PULS    D
        LEAX    2,X
        CMPX    #DECTAB+10
        BLO     PD1
        PULS    D,X,PC

; ---------------------------------------------------------------------------
; Screen layout
; ---------------------------------------------------------------------------
TITLE   LDX     #SCREEN
        LDD     #$1111
TT1     STD     ,X++
        CMPX    #SCREEN+12*160
        BLO     TT1
        LDD     #C_WHT*256+C_TBAR
        JSR     SETCOL
        LDD     #5*256+2
        STD     TCOL
        LDU     #S_TITLE
        JMP     PRSTR

DRAWUI  JSR     TITLE
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDD     #1*256+Y_INFO
        STD     TCOL
        LDU     #S_RAM
        JSR     PRSTR
        LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        LDD     KBYTES
        JSR     PRDECL
        LDA     #'K
        JSR     PRCHR
        LDD     #12*256+Y_INFO
        STD     TCOL
        JSR     BOARDNM
        JSR     PRSTR
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDD     #24*256+Y_INFO
        STD     TCOL
        LDU     #S_CPU
        JSR     PRSTR
        JSR     SHOWSPD
; bank labels (dim if not in the test range)
        CLR     TMPN
DU2     LDA     TMPN
        CMPA    OPTS+O_SB
        BLO     DU3
        CMPA    OPTS+O_EB
        BHI     DU3
        LDD     #C_LGRY*256+C_BLK
        BRA     DU4
DU3     LDD     #C_DGRY*256+C_BLK
DU4     JSR     SETCOL
        LDA     TMPN
        LDB     #ROWP
        MUL
        ADDB    #MAPY
        LDA     TMPN
        ANDA    #1
        INCA
        STD     TCOL
        LDA     TMPN
        JSR     PRNIB
        INC     TMPN
        LDA     TMPN
        CMPA    #16
        BLO     DU2
; legend
        LDD     #1*256+Y_LEG
        STD     TCOL
        LDU     #LEGEND
DU5     LDA     ,U+
        BEQ     DU6
        LDB     #C_BLK
        JSR     SETCOL
        LDA     #92
        JSR     PRCHR
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        JSR     PRSTR
        BRA     DU5
DU6     LDD     #0*256+Y_PASS
        STD     TCOL
        LDU     #S_PASS
        JSR     PRSTR
        LDD     #0*256+Y_BLK
        STD     TCOL
        LDU     #S_BLK
        JSR     PRSTR
        LDD     #0*256+Y_ERR
        STD     TCOL
        LDU     #S_LAST
        JSR     PRSTR
        LDD     #C_GRN*256+C_BLK
        JSR     SETCOL
        LDU     #S_NONE
        JSR     PRSTR
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDD     #0*256+Y_HELP
        STD     TCOL
        LDU     #S_HELP
        JSR     PRSTR
        JMP     SHOWCNT

; SHOWSPD - CPU speed on info line
SHOWSPD LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        LDD     #28*256+Y_INFO
        STD     TCOL
        JSR     PRMHZ
        LDU     #S_NAT
        TST     OPTS+O_NAT
        BNE     SP1
        LDU     #S_NONAT
SP1     JMP     PRSTR

; SHOWST - U = state text, A = colour
SHOWST  LDB     #C_BLK
        JSR     SETCOL
        LDD     #31*256+Y_HELP
        STD     TCOL
        JMP     PRSTR

; BOARDNM - U = name string for detected memory type
BOARDNM LDU     #BN_128
        TST     DETM128
        BNE     BNX
        LDA     DETBNK
        LDU     #BN_512
        CMPA    #1
        BEQ     BNX
        LDU     #BN_DIS
        CMPA    #4
        BLS     BNX
        LDU     #BN_NC3
BNX     RTS

SHOWPASS LDD    #C_WHT*256+C_BLK
        JSR     SETCOL
        LDD     #5*256+Y_PASS
        STD     TCOL
        LDD     PASS
        JMP     PRDEC

SHOWTN  TST     QUIET
        BNE     STNX
        LDD     #C_YEL*256+C_BLK
        JSR     SETCOL
        LDD     #16*256+Y_PASS
        STD     TCOL
        JMP     PRSTR
STNX    RTS

SHOWBLK LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        LDD     #7*256+Y_BLK
        STD     TCOL
        LDD     CURBLK
        JSR     PRNIB
        TFR     B,A
        JMP     PRHEX

SHOWCNT LDD     ERRCNT
        BEQ     SCN1
        LDD     #C_RED*256+C_BLK
        BRA     SCN2
SCN1    LDD     #C_GRN*256+C_BLK
SCN2    JSR     SETCOL
        LDD     #18*256+Y_BLK
        STD     TCOL
        LDD     ERRCNT
        JSR     PRDEC
        LDD     #28*256+Y_BLK
        STD     TCOL
        LDD     BADBLK
        JMP     PRDEC

SHOWLE  LDD     #C_RED*256+C_BLK
        JSR     SETCOL
        LDD     #11*256+Y_ERR
        STD     TCOL
        LDA     #'$
        JSR     PRCHR
        LDA     ERRADR
        JSR     PRHEX
        LDA     ERRADR+1
        JSR     PRHEX
        LDA     ERRADR+2
        JSR     PRHEX
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDU     #S_WR
        JSR     PRSTR
        LDD     #C_WHT*256+C_BLK
        JSR     SETCOL
        LDA     ERREXP
        JSR     PRHEX
        LDD     #C_LGRY*256+C_BLK
        JSR     SETCOL
        LDU     #S_RD
        JSR     PRSTR
        LDD     #C_RED*256+C_BLK
        JSR     SETCOL
        LDA     ERRACT
        JMP     PRHEX

; ---------------------------------------------------------------------------
; Data
; ---------------------------------------------------------------------------
RSVTAB  FDB     $38,$0100,$39,$1800
        FDB     $30,$1F00,$31,$1F00,$32,$1F00,$33,$1F00,$FFFF
MMUTAB  FCB     $38,$39,$3A,$3B,$30,$31,$32,$33
        FCB     $38,$39,$3A,$3B,$30,$31,$32,$33
;               blk  tbar wht  yel  grn  red  cyn  dgry lgry orng
PALTAB  FCB     $00,$08,$3F,$36,$12,$24,$1B,$07,$38,$26,0,0,0,0,0,0
CLS2ST  FCB     ST_ABS,ST_UNT,ST_UNT,ST_SYS
STCOLT  FCB     C_DGRY,C_LGRY,C_GRN,C_RED,C_CYN
DECTAB  FDB     10000,1000,100,10,1

S_TITLE FCC     "COCO 3 MEMORY TESTER 128K-8MB"
        FCB     0
S_RAM   FCC     "RAM:"
        FCB     0
S_CPU   FCC     "CPU:"
        FCB     0
S_6809  FCC     "MC6809"
        FCB     0
S_NAT   FCC     " NAT"
        FCB     0
S_NONAT FCC     "    "
        FCB     0
S_6309  FCC     "HD6309"
        FCB     0
S_TMR   FCC     "TIMER:"
        FCB     0
S_TMR2  FCC     ""
        FCB     0
S_GIME  FCC     " GIME:"
        FCB     0
GNTAB   FDB     S_G86,S_G87,S_GUNK,S_G86X,S_G87X,S_GUNKX
S_G86   FCC     "GIME86"
        FCB     0
S_G87   FCC     "GIME87"
        FCB     0
S_GUNK  FCC     "GIME??"
        FCB     0
S_G86X  FCC     "GIME86-XYZ"
        FCB     0
S_G87X  FCC     "GIME87-XYZ"
        FCB     0
S_GUNKX FCC     "GIME??-XYZ"
        FCB     0
S_MHZ   FCC     "MHZ"
        FCB     0
S_MZUNK FCC     "?.??MHZ"
        FCB     0
MZTAB   FDB     100,10,1
S_MH1   FCC     "ARROWS:SELECT/CHANGE  ENTER:START"
        FCB     0
S_DET   FCC     "BANKS:"
        FCB     0
S_DKEY  FCC     "  + OK  - MISSING"
        FCB     0
S_HELP  FCC     "SPACE:PAUSE BREAK:MENU S:SPEED"
        FCB     0
SS_RUN  FCC     "RUNNING"
        FCB     0
SS_PAU  FCC     "PAUSED "
        FCB     0
SS_STOP FCC     "ERR LIM"
        FCB     0
SS_DONE FCC     "DONE   "
        FCB     0
S_PAD   FCC     "               "
        FCB     0
; menu: label, value-name table (0 = hex digit), spare
ITEMS   FDB     L_SPD,V_SPD,0
        FDB     L_NAT,V_NAT,0
        FDB     L_PAS,V_PAS,0
        FDB     L_ERL,V_ERL,0
        FDB     L_MEM,V_MEM,0
        FDB     L_SB,0,0
        FDB     L_EB,0,0
        FDB     L_T1,V_OO,0
        FDB     L_T2,V_OO,0
        FDB     L_T3,V_OO,0
        FDB     L_T4,V_OO,0
        FDB     L_T5,V_OO,0
L_SPD   FCC     "CPU SPEED       "
        FCB     0
L_NAT   FCC     "6309 NATIVE MODE"
        FCB     0
L_PAS   FCC     "PASSES          "
        FCB     0
L_ERL   FCC     "STOP AFTER ERRS "
        FCB     0
L_MEM   FCC     "MEMORY SIZE     "
        FCB     0
L_SB    FCC     "FIRST 512K BANK "
        FCB     0
L_EB    FCC     "LAST 512K BANK  "
        FCB     0
L_T1    FCC     "ADDR UNIQUENESS "
        FCB     0
L_T2    FCC     "MARCH 00/FF     "
        FCB     0
L_T3    FCC     "MARCH 55/AA     "
        FCB     0
L_T4    FCC     "ADDRESS DATA    "
        FCB     0
L_T5    FCC     "VIDEO RAM BLOCKS"
        FCB     0
V_SPD   FDB     VS0,VS1,VS2
VS0     FCC     "0.89 MHZ        "
        FCB     0
VS1     FCC     "1.79 MHZ        "
        FCB     0
VS2     FCC     "2.86 MHZ        "
        FCB     0
V_NAT   FDB     VN0,VO1
VN0     FCC     "OFF             "
        FCB     0
V_NA    FDB     VNA
VNA     FCC     "N/A ON 6809     "
        FCB     0
V_PAS   FDB     VP0,VP1,VP2,VP3,VP4,VP5,VP6
VP0     FCC     "CONTINUOUS      "
        FCB     0
VP1     FCC     "1               "
        FCB     0
VP2     FCC     "2               "
        FCB     0
VP3     FCC     "5               "
        FCB     0
VP4     FCC     "10              "
        FCB     0
VP5     FCC     "25              "
        FCB     0
VP6     FCC     "100             "
        FCB     0
PASTAB  FDB     0,1,2,5,10,25,100
V_ERL   FDB     VE0,VE1,VE2,VE3,VE4
VE0     FCC     "NEVER           "
        FCB     0
VE1     FCC     "1               "
        FCB     0
VE2     FCC     "10              "
        FCB     0
VE3     FCC     "100             "
        FCB     0
VE4     FCC     "1000            "
        FCB     0
ERLTAB  FDB     0,1,10,100,1000
V_MEM   FDB     VM0,VM1,VM2,VM3,VM4,VM5,VM6
VM0     FCC     "AUTO (DETECTED) "
        FCB     0
VM1     FCC     "FORCE 128K      "
        FCB     0
VM2     FCC     "FORCE 512K      "
        FCB     0
VM3     FCC     "FORCE 1024K     "
        FCB     0
VM4     FCC     "FORCE 2048K     "
        FCB     0
VM5     FCC     "FORCE 4096K     "
        FCB     0
VM6     FCC     "FORCE 8192K     "
        FCB     0
SZBANK  FCB     0,1,1,2,4,8,16
V_OO    FDB     VO0,VO1
VO0     FCC     "OFF             "
        FCB     0
VO1     FCC     "ON              "
        FCB     0
;               spd nat pas erl mem sb eb t1 t2 t3 t4 t5
DEFOPT  FCB     1,  0,  0,  0,  0,  0, 0, 1, 1, 1, 1, 1
OMAXT   FCB     2,  0,  6,  4,  6,  0, 0, 1, 1, 1, 1, 1
BN_128  FCC     "STOCK GIME"
        FCB     0
BN_512  FCC     "STOCK GIME"
        FCB     0
BN_DIS  FCC     "DISTO-TYPE"
        FCB     0
BN_NC3  FCC     "NOCAN3-TYPE"
        FCB     0
LEGEND  FCB     C_GRN
        FCC     " OK "
        FCB     0,C_RED
        FCC     " BAD "
        FCB     0,C_YEL
        FCC     " TEST "
        FCB     0,C_LGRY
        FCC     " WAIT "
        FCB     0,C_CYN
        FCC     " SYS "
        FCB     0,C_DGRY
        FCC     " N/A"
        FCB     0,0
S_PASS  FCC     "PASS:      TEST:"
        FCB     0
S_BLK   FCC     "BLOCK:$    ERRORS:      BAD:"
        FCB     0
S_LAST  FCC     "LAST ERROR:"
        FCB     0
S_NONE  FCC     "NONE"
        FCB     0
S_WR    FCC     "  WROTE:"
        FCB     0
S_RD    FCC     " READ:"
        FCB     0
TN_ALI  FCC     "ALIAS CHECK   "
        FCB     0
TN_UNQ  FCC     "ADDR UNIQUE   "
        FCB     0
TN_M00  FCC     "MARCH 00/FF   "
        FCB     0
TN_M55  FCC     "MARCH 55/AA   "
        FCB     0
TN_ADR  FCC     "ADDRESS DATA  "
        FCB     0
TN_SCR  FCC     "VIDEO BLOCKS  "
        FCB     0

        INCLUDE font.inc

; ---------------------------------------------------------------------------
; Variables (not loaded from disk)
; ---------------------------------------------------------------------------
PROGEND EQU     *
TCOL    RMB     1
TROW    RMB     1
TCNT    RMB     1
FGC     RMB     1
BGC     RMB     1
TMP     RMB     1
TMPB    RMB     1
TMPN    RMB     1
CELLC   RMB     1
CLSV    RMB     1
DIGIT   RMB     1
LZFLG   RMB     1
PADF    RMB     1
QUIET   RMB     1
HAVEERR RMB     1
MEM128  RMB     1
NBANKS  RMB     1
KEYA    RMB     1
KEYB    RMB     1
ERREXP  RMB     1
ERRACT  RMB     1
ERRADR  RMB     3
IS6309  RMB     1
TOPB    RMB     1
FLDS    RMB     1
DETBNK  RMB     1
DETM128 RMB     1
DCNT    RMB     1
ALBLK   RMB     2
DETKB   RMB     2
ISGZ    RMB     1
CNTF    RMB     2
CNTT    RMB     2
CNTR    RMB     2
CNTR2   RMB     2
T24     RMB     3
ACC24   RMB     3
GREV    RMB     1
LASTK   RMB     1
KCOL    RMB     1
KROW    RMB     1
MSEL    RMB     1
ANYDATA RMB     1
OPTS    RMB     NOPTS
OMAX    RMB     NOPTS
STARTBLK RMB    2
ENDBLK  RMB     2
PASLIM  RMB     2
ERRLIM  RMB     2
NBLKS   RMB     2
KBYTES  RMB     2
CURBLK  RMB     2
SPARE   RMB     2
RPTR    RMB     2
PATW    RMB     2
INVW    RMB     2
EXPW    RMB     2
FAILX   RMB     2
FAILD   RMB     2
PASS    RMB     2
ERRCNT  RMB     2
BADBLK  RMB     2
CTAB    RMB     32
STAT    RMB     1024
ALIASF  RMB     1024
DETTAB  RMB     16
VAREND  EQU     *

        END     START
