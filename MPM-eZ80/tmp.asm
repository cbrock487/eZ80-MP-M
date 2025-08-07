	title	"TMP.ASM	Terminal Message Processor and Submit Processor for MP/M"

;	the base of SP has been moved down 4 bytes to make room for the three new Drive/User variables. They have to be kept in
;	Console Data so that the TMP process is re-entrant and provides concurrent processing for all consoles. The DRI version
;	inserted the address of the entry point for the TMP process at the top of Console Data. When the TMP code is executed,
;	SPL points to Console Data + 254.

;	The DRI version has XDOS dynamically building a Process Descriptor and a Console Data page for as many consoles as
;	specified by GENSYS. Now, at boot time, XDOS CALLs TMPinit here. The pages built at assembly time here and all TMPinit does
;	is CALL XDOS as many times as there are Consoles to create a running process for each console.


;	This re-written version uses IX to point to the Process Descriptor of the specifc Console and the IY registers points
;	exactly half way in the middle of the 256 byte Console Data page so that positioned directly access any address within
;	the entire page.

	nolist
	include		OSequates.inc
	list
CR		equ	'M' -64
LF		equ	'J' -64	

;Ofs		equ	-(128-67)	;-(128-71) {original}		;Ofs = offset -move IY to exactly in the middle of Console Data


;	"Pd" = Process Descriptor	"Cd" = Console Data

;	IX -> to base of Pd		IY -> the middle Console Data for TMP varables stored within

;	IY is to point at Connsole Data +127


CD_BUF				equ	-128
CD_Read_Console_Buffer_mx	equ	-128					;number of characters allocated for this Read Console Buffer

CD_BUF_1			equ	-127
CD_Read_Console_Buffer_nc	equ	-127					;number of characters put into buffer

CD_BUF_2			equ	-126
CD_Read_Console_Buffer_c1	equ	-126					;location of first character in buffer


;	IY points here in the exact middle of the 256 byte page

CD_FCB			equ	2
CD_FCB_1		equ	CD_FCB +1
CD_FCB_2		equ	CD_FCB +2
CD_FCB_11		equ	CD_FCB +11
CD_FCB_CR		equ	CD_FCB +32

CD_Submit_Flag		equ	38
CD_Submit_User		equ	40
CD_Console		equ	41
CD_Tmp_User		equ	42

CD_Pname0		equ	46
CD_Pname1		equ	47
;CD_Pname9		equ	48

Drive:			equ	125
SecondDigit:		equ	126
FirstDigit:		equ	127


	external	Xdos.ADL
	public		TMPbase,Console0_data_base,TMPdBase,TmpPd0,TmpPd2,TmpPd4	;for SystemDataPage


;	XDOS init will CALL Function 144 to create a Tmp process for each of the consoles. Link the Process Descriptors here together with the last one with its PD_Link = 0000

	section		Common_Bank

	.assume 	ADL = ADL_mode

TMPdBase:
TmpPd0:			dw		TmpPd1
			db		00				;status
			db		198				;priority
			dw		Tmp0_SPS_top			;SPS
			db		'Tmp0    '			;process name
			db		00				;list/console
			db		00				;MemSeg -do not use 255
			ds		2				;DPARAM
			ds		2				;THREAD
			dw		Console0_data_base		;DMA address
			db		(SystemDrive -1) shl 4		;disk select
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF,BC DE HL
			dw24		TmpPd0				;IX initially points to this PD
			dw24		Console0_data_midpoint		;IY initially points in the middle of this Console's Data
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Tmp0_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'

	section		System_Bank
			
			ds		40
Tmp0_SPS_top:		ds		180
Tmp0_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		TMPentry			;SPL and Entry address: use dw for Z80 mode, dw24 for ADL


	section		Common_Bank

TmpPd1:			dw		TmpPd2
			db		00				;status
			db		198				;priority
			dw		Tmp1_SPS_top			;SPS
			db		'Tmp1    '			;process name
			db		01				;list/console
			db		00				;MemSeg
			ds		2				;DPARAM
			ds		2				;THREAD
			dw		Console1_data_base		;DMA address
			db		(SystemDrive -1) shl 4 | 1	;disk select
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF BC DE HL
			dw24		TmpPd1				;at birth, IX points to this PD
			dw24		Console1_data_midpoint		;at birth, IY points to Console Data
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Tmp1_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'


	section		System_Bank

			ds		40
Tmp1_SPS_top:		ds		180
Tmp1_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		TMPentry			;SPL and Entry address: use dw for Z80 mode



	section		Common_Bank

TmpPd2:			dw		TmpPd3
			db		00				;status
			db		198				;priority
			dw		Tmp2_SPS_top			;SPS
			db		'Tmp2    '			;process name
			db		02				;list/console
			db		00				;MemSeg
			ds		2				;DPARAM
			ds		2				;THREAD
			dw		Console2_data_base	 	;DMA address
			db		(SystemDrive -1) shl 4 | 2	;disk select
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF BC DE HL
			dw24		TmpPd2				;at birth, IX points to this PD
			dw24		Console2_data_midpoint		;at birth, IY points to Console Data
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Tmp2_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'



	section		System_Bank

			ds		40
Tmp2_SPS_top:		ds		180
Tmp2_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		TMPentry			;SPL and Entry address: use dw for Z80 mode


	section		Common_Bank

TmpPd3:			dw		TmpPd4
			db		00				;status
			db		198				;priority
			dw		Tmp3_SPS_top			;SPS
			db		'Tmp3    '			;process name
			db		03				;list/console
			db		00				;MemSeg
			ds		2				;DPARAM
			ds		2				;THREAD
			dw		Console3_data_base	 	;DMA address
			db		(SystemDrive -1) shl 4 | 3	;disk select
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF BC DE HL
			dw24		TmpPd3				;at birth, IX points to this PD
			dw24		Console3_data_midpoint		;at birth, IY points to Console Data
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Tmp3_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'



	section		System_Bank

			ds		40
Tmp3_SPS_top:		ds		180
Tmp3_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		TMPentry			;SPL and Entry address: use dw for Z80 mode

	section		Common_Bank

TmpPd4:			dw		0;TmpPd5
			db		00				;status
			db		198				;priority
			dw		Tmp4_SPS_top			;SPS
			db		'Tmp4    '			;process name
			db		04				;list/console
			db		00				;MemSeg
			ds		2				;DPARAM
			ds		2				;THREAD
			dw		Console4_data_base	 	;DMA address
			db		(SystemDrive -1) shl 4 | 4	;disk select
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF BC DE HL		
			dw24		TmpPd4				;at birth, IX points to this PD
			dw24		Console4_data_midpoint		;at birth, IY points to Console Data
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Tmp4_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'



	section		System_Bank

			ds		40
Tmp4_SPS_top:		ds		66
Tmp4_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		TMPentry			;SPL and Entry address: use dw for Z80 mode


	section		Common_Bank

TmpPd5:			dw		0000
			db		00				;status
			db		198				;priority
			dw		Tmp5_SPS_top			;SPS
			db		'Tmp5    '			;process name
			db		05				;list/console
			db		00				;MemSeg
			ds		2				;DPARAM
			ds		2				;THREAD
			dw		Console5_data_base	 	;DMA address
			db		(SystemDrive -1) shl 4 | 5	;disk select
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF BC DE HL
			dw24		TmpPd5				;at birth, IX points to this PD
			dw24		Console5_data_midpoint		;at birth, IY points to Console Data
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Tmp5_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'



	section		System_Bank

			ds		40
Tmp5_SPS_top:		ds		66
Tmp5_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		TMPentry			;SPL and Entry address: use dw for Z80 mode

;	each Console data base is located in the System Bank and is 256 bytes in size with IY pointing to the middle so it is ready to point to any location within the 256 byte page

Console0_data_base:	ds		128				;character buffer
Console0_data_midpoint:	ds		2				;BUF 127 and 128 address 80h IY +0 AND IY =1
			db		SystemDrive			;81h	CD_FCB	byte 129
			db		'$0$     SUP'			;ending at byte 140
			ds		20				;starting at byte 141
			blkb		4,00				;FCB byte 32 Current Record at byte 161, bytes 163-165 FCB Random Record bytes Submit flag
			db		00,00				;submit user byte and CD_Console    166
			db		00,00,00
			ds		3
			db		00,'c' | %80,'li     ',00	;CliName same as Pname0, Pname9 boolean = 00 for console match with PD not required
			ds		72


Console1_data_base:	ds		128
Console1_data_midpoint:	ds		2				;BUF 127 and 128 address 80h IY +0 AND IY =1
			db		SystemDrive			;81h	CD_FCB	byte 129
			db		'$1$     SUP'			;ending at byte 140
			ds		20				;starting at byte 141
			blkb		4,00				;FCB byte 32 Current Record at byte 161, bytes 163-165 FCB Random Record bytes Submit flag
			db		00,00				;submit user byte and CD_Console    166
			db		01,01,01
			ds		3
			db		01,'c' | %80,'li     ',00	;CliName same as Pname0, Pname9 boolean = 00 for console match with PD not required
			ds		72


Console2_data_base:	ds		128
Console2_data_midpoint:	ds		2				;BUF 127 and 128 address 80h IY +0 AND IY =1
			db		SystemDrive	;2		;81h	CD_FCB	byte 129
			db		'$2$     SUP'	;13		;ending at byte 140
			ds		20		;33		;starting at byte 141
			blkb		4,00		;37		;FCB byte 32 Current Record at byte 161, bytes 163-165 FCB Random Record bytes Submit flag
			db		00,00		;39		;submit user byte and CD_Console    166
			db		02,02,02
			ds		3
			db		02,'c' | %80,'li     ',00	;CliName same as Pname0, Pname9 boolean = 00 for console match with PD not required
			ds		72

Console3_data_base:	ds		128
Console3_data_midpoint:	ds		2				;BUF 127 and 128 address 80h IY +0 AND IY =1
			db		SystemDrive	;2		;81h	CD_FCB	byte 129
			db		'$3$     SUP'	;13		;ending at byte 140
			ds		20		;33		;starting at byte 141
			blkb		4,00		;37		;FCB byte 32 Current Record at byte 161, bytes 163-165 FCB Random Record bytes Submit flag
			db		00,00		;39		;submit user byte and CD_Console    166
			db		03,03,03
			ds		3
			db		03,'c' | %80,'li     ',00	;CliName same as Pname0, Pname9 boolean = 00 for console match with PD not required
			ds		72

Console4_data_base:	ds		128
Console4_data_midpoint:	ds		2				;BUF 127 and 128 address 80h IY +0 AND IY =1
			db		SystemDrive	;2		;81h	CD_FCB	byte 129
			db		'$4$     SUP'	;13		;ending at byte 140
			ds		20		;33		;starting at byte 141
			blkb		4,00		;37		;FCB byte 32 Current Record at byte 161, bytes 163-165 FCB Random Record bytes Submit flag
			db		00,00		;39		;submit user byte and CD_Console    166
			db		04,04,04
			ds		3
			db		04,'c' | %80,'li     ',00	;CliName same as Pname0, Pname9 boolean = 00 for console match with PD not required
			ds		72

Console5_data_base:	ds		128
Console5_data_midpoint:	ds		2				;BUF 127 and 128 address 80h IY +0 AND IY =1
			db		SystemDrive	;2		;81h	CD_FCB	byte 129
			db		'$5$     SUP'	;13		;ending at byte 140
			ds		20		;33		;starting at byte 141
			blkb		4,00		;37		;FCB byte 32 Current Record at byte 161, bytes 163-165 FCB Random Record bytes Submit flag
			db		00,00		;39		;submit user byte and CD_Console    166
			db		05,05,05
			ds		3
			db		05,'c' | %80,'li     ',00	;CliName same as Pname0, Pname9 boolean = 00 for console match with PD not required
			ds		72


;	IX = TMPx PD in common memory	IY = TMP variables inside ConData, lower bank 0

	.assume 	ADL = ADL_mode

TMPbase:
TMPentry:		LD		C,(IY +CD_Console)
			LD		B,00
			LD		HL,SystemDataPage +128
			ADD		HL,BC				;index into the SUBMIT flag array within SystemDataPage

			LD		(HL),B				;force to 00

	;		LD		C,B
			LD.S		(IY +CD_Submit_Flag),B		;force to 00
			LD.S		(IY +CD_Submit_Flag+1),B	;force to 00

			LD		C,146				;Attach Console per the List/Console byte in the Process Descriptor
			CALL		Go_To_Xdos


;	sign on to user console

			LD		E,00
			LD		C,110				;set String Delimeter to work with nulls
			CALL		Go_To_Xdos

			IN0		A,(ZDI_ID_REV)			
			AND		A,A
			JR		Z,$F				;read the CPU revision ID, 0=Acclaim

			LD		HL,%756c50			;'ulP'
			LD		(SignonMsg2),HL
			LD		HL,%202173			;' !s'
			LD		(SignonMsg2 +3),HL		;modify to make it say Acclaim Plus

$$:			LD		DE,SignonMsg
			LD		C,9				;Print String
			CALL		Go_To_Xdos			;send signon message to Console

$$:			LD		DE,60				;60 ticks = 1 second
			LD		C,141				;Delay
			CALL		Go_To_Xdos


;	put $$$.SUB name into relative 0080h buffer next

;-			LD		HL,SubmitFCB & %FFFF		;point to $$$   .SUB file name
;-			LEA		DE,IY +CD_FCB
;-			LD		BC,16
;-			LDIR


;	set $x$.SUB file to user area & try to open

;-			LD		A,'0'
;-			ADD		A,(IY +CD_Console)		;actual user number
;-			LD		(IY +CD_FCB_2),A		;now user into $x$.sub

;-			LD		(IY +CD_FCB_11),'P'		;71 +131= byte 202   make .SUB a .SUP


;	open $x$.SUP

			LEA		DE,IY +CD_FCB
			LD		C,15				;Open File
			CALL		Go_To_Xdos

			INC		A				;see if file opened
			JR		Z,at2				;if not skip it

;-			LD		(IY +CD_FCB_CR),00

			LEA		DE,IY +CD_FCB
			LD		C,20				;Read Sequential
			CALL		Go_To_Xdos

			INC		A				;test for read failure
			PUSH		AF

			LEA		DE,IY +CD_FCB
			LD		C,16				;Close File
			CALL		Go_To_Xdos

			POP		AF				;get file I/O read status
			JR		Z,at2				;if failure detatch console

			LEA		HL,IY +CD_FCB			;byte 69

			LD		BC,257				;preset b to one count
			LD		A,CR
			CPIR

			SUB		A
			LD		(HL),A				;set buffer end to 00

			SUB		C
			LD		B,A
			LD		C,A				;byte count in C

;			LD		(HL),00				;set buffer end to 0
;			LD		C,B				;put B into C
			INC		C				;update C (=01 first)

DECC1:			DEC		C				;count down (= 00 first)
			JR		Z,SHWSTR			;show startup command

			DEC		HL
			DEC		HL
			LD		A,(HL)
			INC		HL
			LD		(HL),A
			JR		DECC1


;	show startup command

SHWSTR:			DEC		HL
			LD		(HL),B

			LD		DE,StartupCmdMsg
			LD		C,9
			CALL		Go_To_Xdos

			JP		at7c


at2:			LD		C,147				;Detach Console
			CALL		Go_To_Xdos


;	once console is attached, this becomes the beginning of the main loop

;	display the Drive/User prompt ....

MainLoop:		LD		C,146				;Attach Console
			CALL		Go_To_Xdos			;if a valid command string, then this releases the Console and suspends this TMP process

			CP		A,A
			JR		NZ,$				;freeze CPU if ever a failure status is returned

at4:			LD		DE,SendCrLfMsg
			LD		C,9
			CALL		Go_To_Xdos			;output a CR and a LF

			LD		A,0F0h
			AND		(IX +PD_Drive_User)		;get the current disk/user from the PD
			RRA
			RRA
			RRA
			RRA
			ADD		A,'A'

			LD		DE,PromptDisplay1
			LD		(DE),A
			LD		C,9
			CALL		Go_To_Xdos			;output ": " as a separator between drive and user #

			LD		A,0Fh
			AND		(IX +PD_Drive_User)

			CP		10
			JR		C,SingleDigitUsr

			EX		AF,AF'				;save a copy for later

			LD		E,'1'
			LD		C,6
			CALL		Go_To_Xdos			;it's a double digit user between 10 and 15 so display a "1"

			EX		AF,AF'
			SUB		A,10				;subtract ten and display the LSB at the prompt

SingleDigitUsr:		ADD		A,'0'
			LD		E,A
			LD		C,6
			CALL		Go_To_Xdos

			LD		DE,PromptDisplay2
			LD		C,9
			CALL		Go_To_Xdos			;output " -> "  as the final part of the system prompt

			LD		(IY +CD_BUF),100

			LD		BC,(IY +CD_Submit_Flag)
			LD		A,B
			OR		C
			JR		NZ,at1

			LD		B,00
			LD		C,(IY +CD_Console)		;copy the Console number from the PD to the Console data variables

			LD		HL,SystemDataPage +128
			ADD		HL,BC				;index into the SUBMIT flag array within SystemDataPage
			LD		A,(HL)
			OR		A
			JP		Z,at6


;	submit is active ...

			LD		HL,SubmitFCB			;source: prototpe FCB	destinaton: CdFCB
;			LD		(HL),SystemDrive		;SystemDrive is defined at assembly time

			LEA		DE,IY +CD_FCB
			LD		BC,16
			LDIR

			LD		A,'0'
			ADD		A,(IY +CD_Console)
	;	LD		(IY +CD_Pname1),A		;change from $$$ to $n$ in the FCB where n = this TMP's console  #

			LEA		DE,IY +CD_FCB

			LD		C,15				;Open File
			CALL		Go_To_Xdos			;open the submit file

			INC		A
			JR		NZ,at3				;branch if Open File operation is a success


;	fall through if opening the submit file failed

			LD		C,(IY +CD_Console)		;copy the Console number from the PD to the Console data variables
			LD		B,00
			LD		HL,SystemDataPage +128
			ADD		HL,BC				;index into the SUBMIT flag array within SystemDataPage
			LD		(HL),B				;force to 00
			JP		at6



at3:			LEA		DE,IY +CD_FCB
			LD		C,35				;Compute File Size
			CALL		Go_To_Xdos			;find the next available record to write to

			LD		A,0Fh
			AND		(IX +PD_Drive_User)		;Get User Number

			LD		(IY +CD_Submit_User),A		;plug user #

at1:			LD		C,(IY +CD_Console)		;copy the Console number from the PD to the Console data variables
			LD		B,00
			LD		HL,SystemDataPage +128
			ADD		HL,BC				;index into the SUBMIT flag array within SystemDataPage
			LD		A,(HL)
			OR		A
			JP		Z,at10a


;	submit active
			LD		C,11				;Get Console Status
			CALL		Go_To_Xdos

;			RRA
;			JR		NC,at5

			BIT		0,A
			JR		Z,$F

			LD		C,1				;Console Input 
			CALL		Go_To_Xdos			;come back only when keyboard is pressed

			JP		at10a
$$:
;at5:
			LD		DE,(CD_Submit_Flag)
			DEC		DE
			LD		(IY +CD_Submit_Flag),E
			LD		(IY +CD_Submit_Flag+1),D

			CALL		GetCurrentUser

			LEA		DE,IY +CD_FCB
			LD		C,33				;Read Random
			CALL		Go_To_Xdos

			OR		A				;test for errors
			JR		Z,at7				;if no errors

			CALL		SetUser				;else go Set User Code

			LD		DE,DiskErrorMsg
			LD		C,9
			CALL		Go_To_Xdos

			JP		at10a


at7:			CALL		SetUser

			LD		DE,(IY +CD_Submit_Flag)
			INC		DE
			LD		(IY +CD_Submit_Flag),E
			LD		(IY +CD_Submit_Flag+1),D

at7c:			LEA		HL,IY +CD_BUF_2

at7a:			LD		A,(HL)
			OR		A
			JR		Z,at7b

			LD		E,A
			PUSH		HL
			LD		C,6				;Console Output
			CALL		Go_To_Xdos

			POP		HL
			INC		HL
			JR		at7a


at7b:			LD		E,CR
			LD		C,6				;Console Output
			CALL		Go_To_Xdos

			JR		at9


;	set up for console buffer

at6:			LD		(IY +CD_Read_Console_Buffer_mx),128 ;set the size of the Read Console buffer for 128 characters

			LEA		DE,IY +CD_Read_Console_Buffer_mx
			LD		C,10				;Read Console Buffer
			CALL		Go_To_Xdos			;let BDOS fill the character buffer

;at9:			LEA		HL,IY +CD_BUF_1
;			LD		A,(HL)

at9:			LD		A,(IY +CD_Read_Console_Buffer_nc) ;point to the number of characters that were returned by the Read Console Buffer system call
			OR		A
			JR		Z,at10				;it is a zero character count, probably just a CR

			CP		5				;look at the character count, was it 5 or more?
			JR		NC,ROT13			;too many characters for a drive specifier

;			INC		HL				;1,2,3 or 4 characters were returned. Now get the first character
			LEA		HL,IY +CD_Read_Console_Buffer_c1

			LD		E,A
			LD		C,A
			LD		B,00				;BC = character count
	;		PUSH		HL				;save the character pointer
			LD		A,':'
			CPIR						;see if any of the 4 or less characters is a colon

	;		POP		HL
		;	LEA		HL,IY +CD_Read_Console_Buffer_c1
			JR		NZ,ROT13
			;no colon here
			LEA		HL,IY +CD_Read_Console_Buffer_c1
			LD		B,E
			CALL		ProcUserDrive

			JR		at10


ROT13:			LD		C,(IY +CD_Read_Console_Buffer_nc)
			LD		B,00

			LEA		HL,IY +CD_Read_Console_Buffer_c1
			ADD		HL,BC
			LD		(HL),B				;insert a null after the character in the buffer

			LD		E,LF
			LD		C,6				;Console Output
			CALL		Go_To_Xdos


;	hand over our attached console to the Cli process

			LEA		DE,IY +CD_Pname0		;DE = Assignment Parameter Block
			LD		C,149				;Assign Console
			CALL		Go_To_Xdos


;	convert Read Console Buffer into a Send Cli buffer by changing the first two bytes in the buffer

			LD		A,(IX +PD_Drive_User)
			LD		(IY +CD_Read_Console_Buffer_mx),A

			LD		A,%0F
			AND		A,(IX +PD_List_Console)
			LD		(IY +CD_Read_Console_Buffer_nc),A

			LEA		DE,IY +CD_Read_Console_Buffer_mx ;DE -> beginning of Cli command buffer
			LD		C,150				;Send Cli Command
			CALL		Go_To_Xdos			;this is where the command line leads to the suspension of the TMP process as Cli process does the next step


;	this is where re-entering the tmp upon a cold or warm boot is resumes execution


at10:			LD		DE,(IY +CD_Submit_Flag)
			LD		A,E
			OR		D
			JP		Z,MainLoop			;at17	no submit file active

			DEC		DE
			LD		(IY +CD_Submit_Flag),E
			LD		(IY +CD_Submit_Flag+1),D

			LD		A,D
			OR		E
			JP		NZ,MainLoop			;at17 submit active, delete one line and continue

at10a:			CALL		GetCurrentUser			;at10a

			LEA		DE,IY +CD_FCB
			LD		C,16				;Close File
			CALL		Go_To_Xdos

			LEA		DE,IY +CD_FCB

			LD		C,19				;Delete File
			CALL		Go_To_Xdos

			CALL		SetUser

			LD		(IY +CD_Submit_Flag),00
			LD		(IY +CD_Submit_Flag+1),00

		;;;;;;;	LD		(IY +CD_Console),C		;copy the Console number from the PD to the Console data variables

			LD		HL,SystemDataPage +128
			ADD		HL,BC				;index into the SUBMIT flag array within SystemDataPage
			LD		(HL),B				;force to 00

			LD		C,39				;Free Drive
			LD		DE,0FFFFh
			CALL		Go_To_Xdos

			JP		MainLoop



;	get current user code

GetCurrentUser:		LD		E,255
			LD		C,32				;GetSet User Code
			CALL		Go_To_Xdos			;get current User

		;	LD		A,%FF
		;	AND		A,(IX +PD_List_Console)


;	put current user code into ram and go set it

			LD		E,(IY +CD_Submit_User)
			LD		(IY +CD_Tmp_User),A		;stash the BDOS provided User #
			JR		GoSetUser


;	set user code

SetUser:		LD		E,(IY +CD_Submit_User)

GoSetUser:		LD		C,32				;GetSet User Code

Go_To_Xdos		PUSH		IX
			PUSH		IY

			CALL.IL		Xdos.ADL

			POP		IY
			POP		IX
			RET



SubmitFCB:		db		SystemDrive
			db		'$$$     SUB',0,0,0,0

SignonMsg:		db		CR,LF,'			MP/M II System Operating System Re-Write ... running at 50 mHz!',CR,LF,LF
			db		'			CPU is eZ80 F91 Acclaim '
SignonMsg2:		db		'     ',CR,LF,LF,00

DiskErrorMsg:		db		'Disk error during submit file read.',00
SendCrLfMsg:		db		CR,LF,00
StartupCmdMsg:		db		CR,LF,'Startup command: ',00
PromptDisplay1:		db		'  ',00
PromptDisplay2:		db		' -> ',00


;	Enter:	B = number of characters returned in buffer (1,2,3 or 4)

ProcUserDrive:		LD		(IY +FirstDigit),00
			LD		(IY +SecondDigit),00
			LD		(IY +Drive),00			;reset the variables

			LD		A,(HL)
			CALL		CheckForUserDigit

			JR		C,NotUser1

			LD		(IY +FirstDigit),A		;put first user digit into place
			DEC		B
			JR		Z,ExitNow
			JR		Check2ndChar


NotUser1:		CALL		CheckForDrive
			JR		C,ExitNow			;it is neither a valid number or a valid drive, abort

			LD		(IY +Drive),A			;done processing first chararcter
			INC		B
			DEC		B
			JR		Z,ExitNow			;only one character was passed, all done


;	look at the second digit

Check2ndChar:		INC		HL
			LD		A,(HL)
			CALL		CheckForUserDigit

			JR		C,NotUser2

			LD		C,A

			LD		A,(IY +FirstDigit)
			AND		A				;see if there is already a first digit

			LD		A,C
			JR		Z,PutDigit2

			LD		(IY +SecondDigit),A
			JR		CheckCharCnt2


PutDigit2:		LD		(IY +FirstDigit),A		;put user digit into place

CheckCharCnt2:		DEC		B
			JR		Z,ExitNow

			JR		Check3rdChar


NotUser2:		CALL		CheckForDrive
			JR		C,ExitNow			;it is neither a valid number or a valid drive, abort

			LD		C,A
			LD		A,(IY +Drive)
			AND		A
			LD		A,C
			RET		NZ				;second drive designation, abort

			LD		(IY +Drive),A			;done processing second character
			INC		B
			DEC		B
			JR		Z,ExitNow


;	look at the third digit

Check3rdChar:		INC		HL
			LD		A,(HL)
			CALL		CheckForUserDigit

			JR		C,NotUser3

			LD		C,A

			LD		A,(IY +FirstDigit)
			AND		A

			LD		A,C
			JR		Z,PutDigit

			LD		(IY +SecondDigit),A
			JR		ExitNow


PutDigit:		LD		(IY +FirstDigit),A		;put second user digit into place
			JR		ExitNow				;check no more than three characters


NotUser3:		CALL		CheckForDrive

			JR		C,ExitNow			;it is neither a valid number or a valid drive, abort

			LD		(IY +Drive),A			;done processing third chararcter

ExitNow:		LD		A,(IY +Drive)
			AND		A
			JR		Z,DoUser			;no user was specified

			SUB		'A'
			LD		E,A
			LD		C,14				;Select Disk
			CALL		Go_To_Xdos

DoUser:			LD		A,(IY +FirstDigit)
			AND		A
			RET		Z				;no drive was assigned

			SUB		'0'
			LD		E,A
			LD		D,0

			LD		A,(IY +SecondDigit)
			AND		A
			JR		Z,CheckUser			;just one digit

			SUB		'0'
			LD		L,A
			LD		H,00

			LD		D,10
			MLT		DE

			ADD		HL,DE				;HL=binary user number

			EX		DE,HL				;DE = binary user number

CheckUser:		LD		HL,-16
			ADD		HL,DE
			RET		C				;abort now

			LD		A,0F0h
			AND		(IX +PD_Drive_User)
			OR		E
			LD		(IX +PD_Drive_User),A		;set the user #
			RET


CheckForUserDigit:	CP		'0'
			RET		C				;less than "0"

			CP		'9' +1
			CCF
			RET						;more than "9"


CheckForDrive:		CP		'a'
			JR		C,AlreadyUpperCase

			CP		'z' +1
			JR		NC,AlreadyUpperCase

			XOR		20h
		;	RES		5,A				;force upper case

AlreadyUpperCase:	CP		'A'
			RET		C				;less than "A"

			CP		'P' +1
			CCF
			RET						;more than "P"

