		title	"XIOS.180 -- banked part of XIOS for MP/M"
	nolist
	include		OSequates.inc
	list

	external	Xbdos,ReadyListRoot,Xdos.ADL
	external	RESBDOSbase,XDOSbase,BNKXDOSbase,BNKBDOSbase
	external	LockListBase,TMPbase,Console0_data_base,ListCP,TMPdBase,SystemData
	external	RAMdestination,ROM_System_Bank_Base,ROM_Common_Bank_Base,ROM_System_Bank_Size,ROM_Common_Bank_Size
	external	SystemImageLength,BrkPt,XDOSinitialize,IntrVectorTable,DoFlagSet,DoDelay

	.comment		"


10 Dec 2024 Changed name of XIOS.ASM to AXIOS.ASM since the Linker links files aiphabetically. All other attemps to get the linker to link XIOS first didn't work.

The code in quotes here has been moved to a separate project: ROMbase-eZ80. This way, this project doesn't touch the internal eZ80 flash ROM. 
As you see immediately below, project ROMbase-eZ80 put a JP.LIL to OverRestarts which is the base address of the external flash ROM.

To keep this project from overwriting code in the eZ80 internal flash ROM, several settings in ZDSII Project Settings are requied:

nder Addresses, ROM range has to start at 100000.
Under Debug settings, the Program Start address has to be changed from 0 to 100000 (without a debugger connection, the dev kit will start at 000000)

The eZ80 internal flash ROM is rated for 10,000 cycles. The external flashROM is rated for 100,000 cycles. This puts all the firmware update wear on the external flash
and no wear at all on the eZ80 internal flash.


	;		org		000000

	JP.LIL		OverRestart


	org		000038h

	JP.LIL		$		;traps the CPU here on a most likely type of crash



Startup code

At reset, this is the first code section that will run after JUMPing here from the eZ80's internal ROM
Per CPU specs, both CPU SP registers are reset to 00:0000 which is one past CPU RAM. Both stack pointers are ready to use.
and the 8K general purpose RAM is also located by reset to FFFE000 - FFFFFF

Initialize eZ80F91 CPU h/w config registers

Works the same in either Z80 or ADL mode. In ADL mode, BC Upper byte is loaded but not used for I/O.
Uses decrement mode since some GPIO load sequences require loading high address registers to low address registers

the code after here depends on code in the eZ80 internal flash ROM jumping to 10 0000h, or using the ZDSII debugger configured to start at 100000 instead of 000000


			Switching Memory Banks:

00 thru 07 -all banks that exist	01 thru 07 -are user banks for user applications	00 is the system bank

FF as a bank has a special meaning ... it means the process is 'resident'
.... it exists (code & data) only in Common memory and therefore does not care about which bank is in place.
ADL code doesn't care about banks so as long as a process is written enitely in ADL code, it can use FF as well.


Here is how the eZ80 facilities enable support of MP/M memory bank switching:

Either or both of internal-to-CPU 8K segments of RAM can overlay RAM anywhere in the 16MB CPU address range. The memory architecture
implemented here overlays 1 8K CPU segment in any MP/M bank in which a CP/M application in executing: E000 -FFFF specifically.

In the XIOS, a subroutine is provided where CALLer arrives with the bank # in A with 8 legal values as described above ...
00 thru 07. A value of FF is to be detected by XDOS (as is currently) which causes it to NOT make the Switch Bank operation.


XDOS executes CALL.ILs itself.

The ADL-mode instructions will move the provided bank # in A register straight into MBASE.

It will next move the value in A into RAM_ADDR_U so that the CPU RAM that is MP/M's Common memory bank will follow the change in MBASE.

it is essential that the code to switch Z80 banks is done here and not in Common Bank

	Enter:	A = Bank #		also, must be entered by using CALL.IL


	XIOS	character I/O entry points

These entry points depend on being entered by Z80 code. These entry points immediately switch to making ADL CALLs
so that all the working code can exist outside of precious Common memory.

here we define the base of Common Bank, currently E000

	"

	section		ROMstart					;effectively:	org		100000h		base address of external flash ROM
	external	SCCinit,XDOSinitialize,Initialize_SPS_top,Initialize_SPL_top

	.assume 	ADL = ADL_mode

;	Program Counter arrives here to start either directly from eZ80 development system or from the eZ80 internal flash ROM at CPU power-on startup

;	begin by executing this table-driven initialization of eZ80 internal hardware


			org 	100000h

			LD		A,11
			LD		HL,CPUinitTable			;& %FFFF

$$:			LD		BC,(HL)				;pick up I/O port and the number of bytes for this blast
			DEC		HL				;point to the first byte

			OTDMR

			DEC		HL				;bump the pointer to align with the next I/O & byte count
			DEC		A
			JR		NZ,$B				;loop until blasts (I/O register groups) are done


;	Move the System image embedded in ROM to its target location in RAM
;	Since vectored interrupts are performed by a bus internal to the CPU regardless of Interrupt Mode, no need to issue an IM   2

CopyImage:		LD		HL,ROM_System_Bank_Base
			LD		DE,RAMdestination		;defined by linker, base of RAM
			LD		BC,ROM_System_Bank_Size		;also calculated by linker
			LDIR						;move System Bank into place from assembler-prepared image

			LD		HL,ROM_Common_Bank_Base
			LD		DE,CommonBase24
			LD		BC,ROM_Common_Bank_Size
			LDIR						;move Common Bank into place from assembler-prepared image

			LD		HL,SystemDataROM
			LD		DE,SystemDataBase
			INC		B				;BC= 256
			LDIR						;move MP/M's SystemDataPage in ROM into place in top page of Common Bank

			LD.SIS		SP,Initialize_SPS_top & %FFFF
			LD		SP,Initialize_SPL_top		;initialize both stack pointers RAM, located in XDOS.ASM

			CALL		SCCinit				;initialize the Zilog SCCs in XCIO.ASM

			LD		A,RAMdestination >> 16		;defined by linker: base of RAM,C0:0000, which is 0000 in Z80 mode
			LD		MB,A				;this is the first bank switch
			STMIX						;enable Mixed Memory Mode operation

			LD		HL,IntrVectorTable >> 8
			LD		I,HL				;base address of interrupt vector table located System Bank
			IM		2
			JP		XDOSinitialize 			;jump to XDOS.ASM to startup MP/M (exiting flash ROM code here)


;	Internal eZ80 CPU configuration register loader table. Loads from high address to low because UART register initialization order requires it

;	format of this table is:

;	outputted bytes (deposit in memory in descending order), I/O address, byte count

;	the number of I/O register load blasts or sequence of bytes must be entered into the E register load above for the OTDMR instruction loop


			db		%00,%3F,%C0,%FF			;PD_DR, PD_DDR, PD_ALT1, PD_ALT2 ...second programming ...works on both Acclaim and Acclaim Plus
			db		PD_ALT2,4

			db		%80,%30,00,00,00,%C0		;INT_P0,INT_P1,INT_P2,INT_P3,INT_P4,INT_P5 demotes RTC to lowest interrupt priority
			db		INT_P5,6

			db		%A7,00,00			;TMR2_CTL,TMR2_IIR,TMR2_DR_L ....%A7 RTC timer clock source, use %97 for Phi source
			dw		546				;TMR2_RR_L,TMR_RR_H	546 = 60 Hz for system TICK timer; XDOS starts timer later
			db		TMR2_RR_H,5			;	
	
			db		%40,%BF,%00,%00			;PB_DR, PB_DDR, PB_ALT1, PB_ALT2
			db		%40,%FF,%00,%FF			;PC_DR, PC_DDR, PC_ALT1, PC_ALT2
			db		%00,%3F,%00,%00			;PD_DR, PD_DDR, PD_ALT1, PD_ALT ... first of two programming of interrupt controller
			db		PD_ALT2,12

			db		%04,%40,%A8  			;CS0_LBR,CS0_UBR,CS0_CTL accessory PCB perpherals -A8 won't work with SCC Rx unless Bx0000 is used for disk buffers
			db		%C0,%C7,%28			;CS1_LBR,CS1_UBR,CS1_CTL
			db		%80,%BF,%28			;CS2 controls LED matrix display and 512K RAM
			db		%20,%00,%78			;CS3 NEW IO selector for CF and SCCs requires modifying base board
			db		MBASE_load, SystemRAMbase	;RAM_CTL, RAM_ADDR_U, 8K CPU RAM enabled at C0E000
			db		RAM_ADDR_U,14

			db		%0B,07,03,03			;UART0_IER, UART0_FCTL, UART0_LCTL  UART0_MCTL
			db		UART0_MCTL,4			;resetting shared register

			db		27,00,06,%80			;UART0_BRG_L, UART0_BRG_H, UART0_FCTL, UART0_LCTL
			db		UART0_LCTL,4			;UART0 setting baud rate: 50,000,000 /16 / 38,400=81; 57,600=54 ;27 = 115,200 54= 57,600 81= 38,400  163 =19,200  326 (%146) =9600 (%@C,%0A)

			db		%0B,07,03,03			;UART1_IER, UART1_FCTL, UART1_LCTL UART1_MCTL
			db		UART1_MCTL,4			;resetting shared register

			db		27,00,06,%80			;UART1_BRG_L, UART1_BRG_H, UART1_FCTL, UART1_LCTL
			db		UART1_LCTL,4			;UART1 setting baud rate

			db		%3C,%CB,CLK_PPD2,2		;power save: disable clocks to peripherals not being used. Parallel ports C and D must stay on for UARTS

			db		%60
CPUinitTable:		db		RTC_CTRL,1			;RTC_ACTRL RTC_CRTL  enable seconds alarm, enable BCD mode and 32768 cystal as source		



;	This is the MP/M System Data Page image -to be moved to the top 256 bytes of Z80 16 bit RAM in Common memory: FF00

SystemDataROM:		db		high SystemDataPage
			db		NumOfConsoles			;number of TMPs
			db		6				;breakpoint resart number
			db		False				;add system call user stacks
			db		True				;bank switched
			db		True				;Z80 version
			db		True				;banked switched BDOS
			db		CommonBankHighByte		;XIOS jump table page
			db		high RESBDOSbase		;RESBDOS page
			dw		0000				;CP/NET configuration address
			db		high XDOSbase			;XDOS base page
			db		high XDOSbase			;base of RSPs (none supported)
			db		high BNKXIOSbase		;base of XIOS in banked memory
			db		high BNKBDOSbase
			db		NumMemSegs			;maximum memory section number
			db		00,CommonBankHighByte,%80,00	 ;bit 7 of 80h indicates Bank 0 is allocated
			db		00,CommonBankHighByte,00,01
			db		00,CommonBankHighByte,00,02
			db		00,CommonBankHighByte,00,03
			db		00,CommonBankHighByte,00,04
			db		00,CommonBankHighByte,00,05
			db		00,CommonBankHighByte,00,06
			db		00,CommonBankHighByte,00,07
			ds		16				;debugger breakpoint vectors
			ds		16				;reserved
			ds		16				;system call user stacks
			db		EnableCPMbits			;CP/M compatibility attributes
			ds		23				;reserved
			dw		288				;number of records in file
			db		60				;number of ticks per second
			db		SystemDrive			;system drive
			db		CommonBankHighByte		;base address of common bank (high byte)
			db		00				;number of RSPs
			dw		ListCP				;Listcp array address (was filled in at runtime)
			blkb		16,00				;submit flag array
			blkb		38,00				;copyright message +2
			db		20,02,64,00,21			;serial number	20-576-21
			db		MaxLockedRecords		;maximum locked records per process
			db		MaxOpenFiles			;maximum open files per process
			dw		NumOfListItems			;number of list items
			dw		LockListBase			;not (now) page aligned and in BNKBDOS	
			db		MaxLockedRecords		;total system locked records per system
			db		MaxOpenFiles			;total system open files per system
			db		True				;dayfile logging
			db		SystemDrive			;temp file drive
			db		NumOfList			;number of printers
			ds		44				;reserved -used as a stack area during initialization
			db		high BNKXDOSbase
			db		high TMPdBase
			db		high Console0_data_base		;in TMP.asm
			dw		Xbdos				;MP/M application system call entry point
			db		high TMPbase
			db		00				;number of banked RSPs
			db		00				;BRSP base address
			dw		0000				;BRSP link
			dw		SystemData			;SYSDAT -in XDOS.180
			dw		0000				;RSP link
	


;	Device-specific intilization complete. -interrupts are enabled later in XDOS.ASM This initialization section is CALLed by XDOS after the OS has been launched,
;	so that XIOS can take care of anything that benefits from being  performed after the OS is launched
;	section		System_Bank					;first allocation of System Bank code as well as fist allocation of any RAM

	.assume		ADL = ADL_mode
	public		XIOSinit2


BNKXIOSbase:
XIOSinit2:		LD		A,01
			OUT0		(TMR2_IER),A			;now is a good time to start the timer


	comment		"
				;uncomment when RTC needs to be set
			LD		A,21h
			OUT0		(RTC_CTRL),A			;unlock writing, stop counting

			LD		A,22h
			OUT0		(RTC_HRS),A

			LD		A,57h
			OUT0		(RTC_MIN),A

			LD		A,00
			OUT0		(RTC_SEC),A

			LD		A,02
			OUT0		(RTC_DOW),A

			LD		A,11h
			OUT0		(RTC_MON),A

			LD		A,26h
			OUT0		(RTC_DOM),A

			LD		A,24h
			OUT0		(RTC_YR),A

			LD		A,20h
			OUT0		(RTC_CEN),A

			LD		A,00
			OUT0		(RTC_ASEC),A

			LD		A,60h
			OUT0		(RTC_CTRL),A			;lockout writing, start counting

	"

			IN0		A,(RTC_YR)
			CALL		BCD_to_binary			;convert A from BCD to binary

			LD		B,A
			CALL		DivideByFour			;C = # of leap years, B = # of years since 2000

			LD		IY,#(365 *22) +7		;number of days from Jan 1, 1978 thru Dec 31, 1999
			LD		DE,365

$$:			ADD		IY,DE
			DJNZ		$B				;add 365 days for each year past 2000

			ADD.S		IY,BC				;add in 1 day for each leap year


			IN0		A,(RTC_MON)
			CALL		BCD_to_binary

			LD		B,A

			LD		D,00
			LD		HL,Days_per_month

			LD		E,(HL)

$$:			ADD		IY,DE
			INC		HL
			DJNZ		$B

			IN0		A,(RTC_DOM)
			CALL		BCD_to_binary
			LD		E,A
			ADD		IY,DE
			LD.SIS		(SystemData & %FFFF),IY

			LD.SIS		HL,SystemData +2 & %FFFF

			IN0		A,(RTC_HRS)
			LD.S		(HL),A

			IN0		A,(RTC_MIN)
			INC.S		HL
			LD.S		(HL),A

			IN0		A,(RTC_SEC)
			INC.S		HL
			LD.S		(HL),A

			IN0		A,(RTC_CTRL)			;reset any conditions in the RTC like Sleep Mode Recovery Reset

			IN0		A,(RTC_SEC)
			CP		A,A
			INC		A
			DAA						;increment alarm second value by one, using BCD arithmetic
			CP		A,%60				;check if valid
			JR		C,$F

			SUB		A,A
$$:			OUT0		(RTC_ASEC),A

			LD		A,01h
			OUT0		(RTC_ACTRL),A			;enable interrupts
			RET.L


Days_per_month:		db	0,31					;January
			db	28					;February
			db	31,30,31,30				;Mar-Jun
			db	31,31,30				;Jul-Sep
			db	31,30,31				;Oct-Dec


;	multiply nibble by 10 and save it

BCD_to_binary:		LD		B,A				;save original BCD value in B
			AND		A,%F0				;mask of upper nibble
			RRCA						;shift right 1 bit
			LD		C,A				;C = upper nibble x 8
			RRCA						;shift right 2 more times
			RRCA						;A = upper nibble x 2
			ADD		A,C
			LD		C,A				; C = upper nibble x (8+2)

;	get lower nibble and add it to the binary equivalent of the upper nibble 

			LD		A,B
			AND		A,%0F
			ADD		A,C
			RET


DivideByFour:		LD		C,-1

$$:			INC		C
			SUB		4
			RET		Z				;original number is divisible by 4

			JR		NC,$B
			RET

$$:			LD		C,01
			RET						;End of initializtion code in ROM


	section		System_Bank					;first allocation of System Bank code as well as fist allocation of any RAM

	align		512						;interrupt vector table is required to align with 512 byte address boundries
	external	UART0intr,UART1intr,SCC0intr,SCC1intr		;referenced in XCIO.ASM

IntrVectorTable:	blkl		23
			dl		Timer2intr			;System Tick
			blkl		27 -24
			dl		RTCintr				;C0x06C
			dl		UART0intr			;C0x070
			dl		UART1intr			;C0x074
			blkl		32
			dl		SCC0intr			;C0x0F8
			dl		SCC1intr			;C0x0FC


	external	ReadyListRoot.24
	public		SelectMemoryAlt

SelectMemoryAlt:	Switch_Bank

			LD	(ReadyListRoot.24 +2),A
			RET.L


;	start or stop the 1/60 second clock when needed by XDOS   -controlled by XDOS code in Common

	public		DelayClockState.24

DelayClockState.24:	db	00					;non-zero value initiates Flag Set CALL

	.assume		ADL = ADL_mode

	external	DispatchFromInt, ReadyListRootADL, DispStack,XdosIX.ADL, RLR_pointer.24
	public		Timer2intr


Timer2intr:		PUSH		IX
			LD		IX,(ReadyListRoot.24)		;6

			LD		(IX +PD_BC_save),BC		;stash BC
			POP		BC
			LD		(IX +PD_IX_save),BC		;stash IX from BC

			PUSH		AF
			POP		BC
			LD		(IX +PD_AF_save),BC		;stash AF from BC
			LD		(IX +PD_DE_save),DE		;stash DE
			LD		(IX +PD_HL_save),HL		;stash HL
			LD		(IX+ PD_IY_save),IY


;	so far:	all registers including SPS are saved except the alternate register set and IX is already poinitng to our PD

			IN0		A,(TMR2_IIR)			;reset the interrupt

PrepareForExit:		LD		A,(DelayClockState.24)
			AND		A,A

			LD		IYL,A				;set E for XDOS CALL from DelayClockState. Enter with flag #in IYL
			CALL.IL		NZ,DoFlagSet			;if NZ, go directly to XDOS Flag Set function bypassing Function Table lookup since we know where to find it

			JP		DispatchFromInt


;	Real Time Clock interrupt	... interrupts exactly once per second. updates seconds, minutes, hours and days as needed on Sysdata Page
;	register usage:	AF,HL

	external	Hour, Min, Sec	;bytes 2,3 and 4 of SystemData in XDOS
	public		RTCintr

RTCintr:		PUSH		AF
			IN0		A,(RTC_CTRL)			;clear the interrupt
			IN0		A,(RTC_SEC)			;look at the current value of Seconds
			CP		A,A				;clear CF
			INC		A
			DAA						;increment alarm second value by one, using BCD arithmetic
			CP		A,%60				;test to see if alarm was set for second 59
			JR		C,Advance_Second_Alarm

			SUB		A,A				;rolling over from 59: set the alarm seconds for 00
Advance_Second_Alarm:	OUT0		(RTC_ASEC),A			;update the Second Alarm to one second from now

			IN0		A,(RTC_SEC)			;once every second, update Seconds in XDOS and see if the minute just changed
			LD.SIS		(Sec & %FFFF),A

			AND		A,A
			JR		NZ,RTC_int_exit

			IN0		A,(RTC_MIN)			;once every minute, update Minutes in XDOS and see if we need to update Hours
			LD.SIS		(Min & %FFFF),A

			AND		A,A
			JR		NZ,RTC_int_exit

			IN0		A,(RTC_HRS)			;once every hour, update Hours in XDOS and see if it is midnight
			LD.SIS		(Hour & %FFFF),A

			AND		A,A
			JR		NZ,RTC_int_exit

			PUSH		HL				;at midnight, advance the number of days since Jan 1, 1978

			LD.SIS		HL,(SystemData & %FFFF)
			INC		HL
			LD.SIS		(SystemData & %FFFF),HL		;rollover the day

			POP		HL

RTC_int_exit:		POP		AF
			EI
			RET.L


;	LED matrix display routine;this the process that lights up th 5x7 LED matrix on the host development board

;	The 5X7 LED matrix display is located on the Zilog eZ80 host PCB. It runs as its process with a low priority -only the Idle process is loawer. 
;	It consumes very few CPU cycles since it is "suspended" from the CPU resource nearly 100%% of the time. Every 200ms, it wakes up, reads the
;	7 bit refresh register and writes it out to the LED matrix port. Makes for a randomized, but periodic display that visually inicates this OS is running.


	.assume		ADL = ADL_mode

	if	RandomLEDpattern	;this version lights pixels randomly

LEDdsplyEntry:		LD		A,B			;retrieve Refresh register value from 200 ms ago
			LD		(800001h),A		;write to the 5x7 LED matrix

			LD		A,R			;obtain the 7-bit refresh rgister
			LD		B,A			;store Refresh value for next pass ... all registers are saved during process suspensions
			SET		7,A			;keeps EM_0 from contention with Compact Flash
			LD		(800000h),A		;write to the 5x7 LED matrix
								;IY = 000012	... preloaded with # of system ticks to delay that DoDelay will use
			CALL.IL		DoDelay			;delay exactly 200ms -runs only 5 times per second

			JR		LEDdsplyEntry


	else			;this version lights pixels 1 dot at a time, randomly

LEDdsplyEntry:		LD		DE,000000

$$:			LD		HL,LEDtable
			LD		A,R
			AND		A,%1F
			LD		E,A
			ADD		HL,DE
			ADD		HL,DE
			LD		A,(HL)
			LD		(800001h),A

			INC		HL
			LD		A,(HL)
			LD		(800000h),A

			CALL.IL		DoDelay			;delay exactly 200ms -runs only 5 times per second

			JR		$B


LEDtable:		dw		%011E,%011D,%011B,%0117,%010F
			dw		%021E,%021D,%021B,%0217,%020F
			dw		%041E,%041D,%041B,%0417,%040F
			dw		%081E,%081D,%081B,%0817,%080F
			dw		%101E,%101D,%101B,%1017,%100F
			dw		%201E,%201D,%201B,%2017,%200F
			dw		%401E,%401D,%401B,%4017,%400F

			dw		%011E,%011D,%011B,%0117,%010F
			dw		%021E,%021D,%021B,%0217,%020F
			dw		%041E,%041D,%041B,%0417,%040F
			dw		%081E,%081D,%081B,%0817,%080F
			dw		%101E,%101D,%101B,%1017,%100F
			dw		%201E,%201D,%201B,%2017,%200F
			dw		%401E,%401D,%401B,%4017,%400F
	endif
			ds		60			;SPL stack area
LEDdsply_SPL_top:	db		03			;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		LEDdsplyEntry		;SPL and Entry address: use dw for Z80 mode, dw24 for ADL


	segment		Common_Bank

	external	Bconst,Bconin,Bconout,Blist,Xbdos						;in ResBDOS
	external	ConsoleStatusADL, ConsoleInputADL, ConsoleOutputADL, ConOutStatusADL		;in XCIO
	external	SectorTranslate,HomeDisk,SetTrack,SetSector,SetDMAaddress,ReadDisk,WriteDisk	;in XDB			
	public		DrctJmpTbl, WarmBoot

	.assume		ADL = Z80_mode


;	MP/M compatible XIOS Jump Table		at base of Common Bank, currently at Z80 address E000

DrctJmpTbl:		JP		WarmBoot & %FFFF
			JP		WarmBoot & %FFFF
			JP		Bconst & %FFFF			;first we must find the device number for these
			JP		Bconin & %FFFF
			JP		Bconout & %FFFF
			JP		$  & %FFFF			;Blist & %FFFF
			JP		ConsoleStatus & %FFFF
			JP		ConsoleInput & %FFFF
			JP		ConOutStatus & %FFFF
			JP		ConsoleOutput & %FFFF


WarmBoot:		LD		C,00
			JP		Xbdos & %FFFF

ConsoleStatus:
			CALL.IL		ConsoleStatusADL
			RET

ConsoleInput:
			CALL.IL		ConsoleInputADL
			RET

ConOutStatus:
			CALL.IL		ConOutStatusADL
ListOutput:		RET


ConsoleOutput:
			CALL.IL		ConsoleOutputADL
			RET

	comment	"
	IF	BuildCPMjmpTable


;	CP/M 2.2 compatible BIOS Jump Table for CP/M applications that execute direct BIOS calls

DrctJmpTbl:		JP		WarmBoot & %FFFF
			JP		WarmBoot & %FFFF
			JP		Bconst & %FFFF			;first we must find the device number for these
			JP		Bconin & %FFFF
			JP		Bconout & %FFFF
			JP		Blist & %FFFF
			JP		$ & %FFFF			;Punch
			JP		$ & %FFFF			;Reader
			JP		Home & %FFFF
			JP		SelDsk & %FFFF
			JP		SetTrk & %FFFF
			JP		SetSec & %FFFF
			JP		SetDMA & %FFFF
			JP		Read & %FFFF
			JP		Write & %FFFF
			JP		$ & %FFFF			;ListStatus
			JP		SecTran & %FFFF
			JP		ConsoleStatus & %FFFF
			JP		ConsoleInput & %FFFF
			JP		ConOutStatus & %FFFF
			JP		ConsoleOutput & %FFFF

	ELSE

Home:
			CALL.IL		HomeDisk
			RET

SelDsk:
			LD		C,E			;disk requested arrives in C. BNKBDOS wants it in E
			LD		C,14			;Function 14 Select Disk
			CALL		Xbdos & %FFFF
			RET

SetTrk:
			CALL.IL		SetTrack
			RET

SetSec:
			CALL.IL		SetSector
			RET

SecTran:
			CALL.IL		SectorTranslate
			RET

SetDMA:
			CALL.IL		SetDMAaddress
			RET

Read:
			CALL.IL		ReadDisk
			RET

Write:
			CALL.IL		WriteDisk
			RET
	"

;	Process Descriptor for the LED 5x7 dot matrix display

	public		LEDdsplyPD

LEDdsplyPD:		dw		0000			;PD link
			db		00			;process status
			db		198			;process priority
			dw		0000
			db		'LEDdsply'
			db		00			;Console attached to this process
			db		255			;Bank 255 means bankswitching not needed since all code is in ADL mode
			ds		2			;Delay Parameter
			ds		2			;Thread
			dw		2			;DMA address
			db		00			;drive/user
			ds		2			;DCNT
			ds		1			;SEARCHL
			ds		2			;SEARCHa
			ds		2			;PD extent
			ds		12			;registers AF,BC,DE and HL	
			dw24		LEDdsplyPD		;at birth, IX points to this PD for convenience
			dw24		000012			;IY preloaded with # of system ticks to delay
			ds		2			;not currently used
			ds		2			;PD extension
			dw24		LEDdsply_SPL_top	;SPL
			ds		4 * 3			;AF' BC' DE' HL'
