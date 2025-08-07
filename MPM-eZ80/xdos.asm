		title	MP/M II XDOS

;	XDOS.ASM Bruce Jones August 15, 1986	Chris Brock circa 1986-1992 & again in 2011 & 2012, 2024 and 2025	First eZ80 version May 2013

;	all of XDOS resides in the System bank except for a few bytes of Z80 that must reside in the Common bank

	nolist
	include		OSequates.inc
	list

	external	BnkBdosInit,ResBdosInit.ADL,Xbdos.Z80,XIOSinit2,TmpPd0,XmodemRcv_Pd,BrkPt,ResetCompactFlash,LEDdsplyPD


;	XIOS jumps here after it completes its inialization. This is thr first occurance of exectable RAM
;	first order of business: switch CPU CS0 chip select from MREQ to IORQ. It has to be performed here since ROM is accessed by chip select CS0


	segment		System_Bank
	public		XDOSinitialize,Dispatcher.ADL
	.assume 	ADL = ADL_mode


;		initialize XDOS, BNKBDOS, RESBDOS & TMP

XDOSinitialize:
			CALL.IL		ResetCompactFlash

			CALL.IL		BnkBdosInit			;Initialize BNKbdos

			CALL.IL		ResBdosInit.ADL			;get ResBDOS initialized

			LD		DE,LEDdsplyPD			;code located in AXIOS.ASM
			LD		C,144				;Create Process
			CALL.IL		Xdos.ADL
		
			LD		DE,CliPD			;pre-linked to AttachPD amd TickPD, so these will be started up, too
			LD		C,144				;Create Process
			CALL.IL		Xdos.ADL

			LD		DE,TmpPd0			;code located in TMP.ASM
			LD		C,144				;CreateProcess
			CALL.IL		Xdos.ADL			;initialize the Terminal Message Processes

		;	LD		DE,XmodemRcv_Pd			;code located XmodemRCV.ASM
		;	LD		C,144				;Create Process
		;	CALL.IL		Xdos.ADL

			LD		C,13				;ResetDiskSys
			CALL.IL		Xdos.ADL

			CALL.IL		XIOSinit2			;XIOS has some things to do after the OS has been started up

			LD		A,255				;in ADL mode, Bank switching is irrelevant
			LD		(IdlePD +PD_MemSeg),A		;change Bank to Resident so that bank switching is no longer performed for Idle

IdleEntry:		JP		IdleEntry			;idle loop choice 1: appoximates HALT LED with address dominant in the display

;			JR		IdleEntry			;idle loop choice 2: puts the address of dominant RET op code from interrupt in display

;$$:			HALT
;			JR		$B				;idle loop choice 3 ... debugger can't break in if CPU enters HALT state



;	User Bank SPL stack areas

Bank_SPL_size		equ		180 +4

			ds		180				;SPL stack area
Bank1_SPL:		db		02				;all CP/M appliations require using 02 here to start life in 16-bit Z80 mode
			dw24		%000100

			ds		180				;SPL stack area
Bank2_SPL:		db		02
			dw24		%000100

			ds		180				;SPL stack area
Bank3_SPL:		db		02
			dw24		%000100

			ds		180				;SPL stack area
Bank4_SPL:		db		02
			dw24		%000100

			ds		180				;SPL stack area
Bank5_SPL:		db		02
			dw24		%000100

			ds		180				;SPL stack area
Bank6_SPL:		db		02
			dw24		%000100

			ds		100				;SPL stack area
Bank7_SPL:		db		02
			dw24		%000100


	segment		Common_Bank
	public		XDOSbase					;this is just for plugging into SysDataPage

XDOSbase:
IdlePD:			dw		0000
			db		00				;process status IDLE is and always will be Ready To Run
			db		255				;process priority IDLE is the lowest priority
			dw		0000				;SPS
			db		'Idle    '			;name
			db		00				;console attached to this process
			db		255				;memseg also aka bank#
			ds		2				;"Dparam" or "b"
			ds		2				;Thread
			dw		0000				;DMA address
			db		00				;drive/user
			ds		2				;Delay Count
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;AF BC DE HL	
			dw24		IdlePD				;at birth, IX points to this PD for convenience
			ds		3				;IY
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Idle_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'


	section		System_Bank
	public		Initialize_SPS_top,Initialize_SPL_top

			;ds		12				;SPS stack area SPS never used for this process
Initialize_SPS_top:
			ds		60				;SPL stack area
Initialize_SPL_top:
Idle_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL mode
			dw24		IdleEntry			;SPL and Entry address: use dw for Z80 mode, dw24 for ADL mode


;	Begin RLSMX.ASM code


;	Release a Process from a Mutual Exclusion Queue

;	Enter: IX => PD,  QueueListRoot = queue to evaluate, BC = 

	segment		Common_Bank

XqlrAdr:		ds		3

	section		System_Bank

	.assume 	ADL = ADL_mode

ReleaseMX:
			LD.SIS		IY,(QueueListRoot & %FFFF)

QueueLoop:		CP		A,A
			SBC		HL,HL				;zero HL and Carry Flag

			LEA		DE,IY+0				;make DE a copy of IY

			SBC		HL,DE
			RET.L		Z				;we've reached the end of the linked list of queues, exit

			LD		HL,%00584D			;to test for ASCII 'MX' ... although actually ordered 'XM'
			LD.SIS		DE,(IY +QCB.Name_0)

			CP		A,A
			SBC		HL,DE				;test the first two characters of the queue name for being 'MX'
			JR		NZ,LoopQueue			;this isn't a mutual exclusion queue, try the next queue in the queue linked list
		
			LD.SIS		DE,(IY +QCB.Message_Count)	;let's look at the message count in this MX queue

			SBC		HL,HL				;clear HL to 0000
			SBC		HL,DE
			JR		NZ,LoopQueue			;there are messages, try the next queue in the linked list of queues

			LD.SIS		DE,(IY +QCB.Buffer)		;read in the first address in the queue buffer area
			LEA		HL,IX+0				;make HL = -> PD

			CP		A,A
			SBC		HL,DE
			JR		NZ,LoopQueue			;que.PDadress is not = rlsPDadr then try the next queue

			LD.SIS		(XqlrAdr & %FFFF),IY		; return	= cWriteq (.xqlradr)

			PUSH		IY				;save pointer to the current queue 
			LD.SIS		IY,XqlrAdr & %FFFF		;use this work space
			CALL.IL		DoConWriteQueue			;this will release this process from holding this MX queue

			OR		A,A
			JR		NZ,$				;freeze in place if an error was returned

			POP		IY				;recover -> to the MX queue
LoopQueue:
			LD.SIS		IY,(IY +0)			;advance to the next queue in the queue linked list
			JR		QueueLoop

;	End RLSMX.ASM code


;	Begin RLSDEV.ASM code


Device:			ds		1
RlsDevSub:		ds		3

	;.assume 	ADL = Z80_mode


RlsList:		LD		DE,ListAttachTable
			LD		HL,RlsListSubr
			JR		RlsDevice


RlsConsole:		LD		DE,ConAttachTable
			LD		HL,RlsConsSubr

RlsDevice:		LD		(RlsDevSub),HL
			XOR		A

RlsDevLoop:		LD		(Device),A
			CP		A,NumOfConsoles			;up to 16 number of devices (that that the OS supports)
			RET		Z				;never found a match

			LD.S		A,(DE)
			INC		DE
			CP		C
			JR		NZ,RlsDevCont

			LD.S		A,(DE)
			CP		B
			JR		NZ,RlsDevCont

			LD		HL,RlsDevCont
			PUSH		HL
			LD		HL,(RlsDevSub)
			PUSH		HL
			LD		HL,PD_List_Console
			ADD		HL,BC
			LD		A,(Device)
			RET


RlsDevCont:		INC		DE
			LD		A,(Device)
			INC		A
			JR		RlsDevLoop


RlsConsSubr:		PUSH		DE
			PUSH		BC

			LD		IXL,C
			LD		IXH,B				;IX -> PD

			LD		(HL),A
			CALL.IL		DetachConsole

			POP		BC
			POP		DE
			RET


RlsListSubr:		PUSH		DE
			PUSH		BC
			RRCA
			RRCA
			RRCA
			RRCA
			LD		(HL),A
			CALL.IL		DetachList

			POP		BC
			POP		DE
			RET

;	End RLSDEV.ASM code


;	Begin CLI.ASM code

	section		Common_Bank

TfcbDefault:		blkb		13,00
			db		'           '
			blkb		5,00
			db		'           '
			blkb		10,00

	section		System_Bank

PrgLdErrMess:		db		'Program load errror$',00
CliAbortMess:		db		'Cli abort$',00
AbsTPAmess:		db		'TPA not available$',00
BlankFileMess:		db		'Blank file type required$',00
QueueFullMess:		db		'Queue full$',00
BadEntryMess:		db		'Bad entry$',00
MsgQuedMess:		db		'Message Qued$','M' -64,'J' -64,'$',00
UserMess:		db		'  (User 0)$',00


;	convert buffer to upper case

;	Enter:	DE -> source buffer		
;		HL -> destination buffer
;		B = number of characters to convert in the string

	.assume 	ADL = ADL_mode

MakeBuffUcase.ADL:
			LD.S		A,(DE)
			RES		7,A				;force the character to 7-bit ASCII

			CP		A,'a'
			JR		C,$F				;non-alphabetic character

			CP		A,'{'
			JR		NC,$F				;non-alphabetic character

			RES		5,A				;this changes alphabet characters to upper case
$$:
			LD.S		(HL),A				;write character out to destination buffer
			INC		DE
			INC		HL
			DJNZ		MakeBuffUcase.ADL

			RET.L


	 .assume	ADL =	Z80_mode

BasePageImage2:		JP	CommonBankBase16 +3 & %FFFF		;JP    MPM BIOS	 warm boot entry .... one table entry past JP CommonBase currently E000				
			blkb	2,00
			JP	CommonBankBase16 -3 & %FFFF		;JP    RESBDOS .. entry always -> the 3 last bytes at the top of a user bank
			blkb	24,00


;	insert DbaseMod at basepage + 20h	DBASE app has been patched with a RST 20h
;	this is a special subroutine to be called by modified DBASE 2.43* to allow suspended CONIN calls

			EXX						;RST 20 is all it takes from a modified dBase app
			LD	C,03					;Raw Console Input
			CALL	Xbdos & %FFFF				;alternates used: CommonBankBase16 -3 and 0005

			LD	(4867h),A
			AND	A,A
			EXX
			RET

			blkb	4,00					;12 bytes for dbase routine
			JP	BrkPt & %FFFF				;RST 30 for RDT

			blkb	37,00					;37
			dw	TerminateUser & %FFFF			;this needs to be at base +58h, SPS -> to 58h at the inception of all .COM loads
			blkb	55,00					;TerminateUser is a simple XDOS Terminate Process call located in the CommonBank 55


;	in preparing for a.COM application loadand launch, setup the User Bank

	external	Xbdos_breakpoint,Xbdos
	.assume		ADL = ADL_mode

SetupBasePage.ADL:	LD		A,MB
			LD		(UserBankPntr.24 +2),A
			LD		DE,(UserBankPntr.24)		;this is a 24bit pointer to the User Bank

			LD		HL,CommonBankBase16 -3 & %FFFF
			ADD		HL,DE

			LD		BC,Xbdos & %FFFF shl 8 | %0000C3
			LD		(HL),BC				;insert a JP BDOS at the last three bytes at the top of the user bank

			LD		HL,BasePageImage2
			LD		BC,5Ah				;90
			LDIR
			RET.L


;	setup the Process Decriptor for the .COM app about to be launched

PDinit.ADL:
			LD.SIS		IX,(ReadyListRoot & %FFFF)	;IX is the current running process executing code here
			LD.SIS		IY,(PDadr & %FFFF)		;IY -> the PD being crafted for the .COM app. PDadr must be in Common

			LD		HL,000000
			LD.S		(IY +PD_Link),HL		;mark PD_Link as end of linked list
			LD.S		(IY +PD_Status),Ready_To_Run
			LD.S		(IY +PD_Priority),201

			LD.S		A,(IX +PD_MemSeg)
			LD.S		(IY +PD_MemSeg),A

			LD		HL,%000058			;		000058h
			LD.S		(IY +PD_SPS_save),HL		;Z80 mode SP will point to 0058 where a vector to XIOS warm boot is ...actually Terminate Process
			
			LD		HL,%000080
			LD.S		(IY +PD_DMA),HL			;set the default DMA address to 0080

			LD.SIS		A,(DiskSelect & %FFFF)
			LD.S		(IY +PD_Drive_User),A


;	set SPL to a Bank-specific stack area in System Bank

			LD		HL,Bank1_SPL
			LD		E,Bank_SPL_size

			LD		A,MB
			AND		A,%07				;determine existing Bank by reading in MBASE register
			DEC		A				;since Bank 0 is already permanently in use and there is no Bank 0 in this table
			LD		D,A
			MLT		DE				;also clears Upper byte of DE
			ADD		HL,DE

			LD.S		(IY +PD_SPL_save),HL		;set what will be this new application process' SPL at conception
			LD.S		(IY +PD_SPL_save +2),SystemRAMbase

			LD		DE,%010002			;02 for Z80 mode, 0100h for standard TPA 0100h application start address
			LD		(HL),DE

			LD		B,8
			LEA.S		HL,IY +PD_name_0		;make HL -> to PDname in the proto PD

			LD		DE,ProtoFCB +1
			CALL.IL		MakeBuffUcase.ADL		;make sure the program name is upper case

			LD.S		A,(IX +PD_List_Console)
			LD.S		(IY +PD_List_Console),A		;copy the List/Console of the current runingPD over to the proto PD

			LD.SIS		A,(MemDescriptor & %FFFF)
			LD		H,A
			LD		L,00
			LD.SIS		(ProcBasePage & %FFFF),HL	;set ProcBasePage = the bank base addres


;	DRIfix:	This routine is a DRI inserted patch.. It references address 96 within System Data Page,
;	which had never been documented, however 96h is inserted by GENSYS after capturing whether to use CP/M compatibilty bits in FCBs
;	GENSYS.COM asks "enable compatibility attributes?". See OSOPTS.EQU

			LD		(IY +PD_Compatibility_Bits),00	;clear this
			LD		A,EnableCPMbits			;either 00 or FF, True or False depending
			OR		A,A
			RET.L		Z

			LD		BC,%0480			;b=4 for DJNZ, 80 is for setting bit 7
			LD		HL,ProtoFCB +1			;point to first byte Name in prototype FCB
LE65B:
			BIT.S		7,(HL)
			INC.S		HL
			JR		Z,LE665				;detect bit 7 of a chracter in Name of ProtoFCB, skip next operation if bit is 0

			LD.S		A,(IX +PD_Compatibility_Bits)
			OR		A,C
			LD.S		(IX +PD_Compatibility_Bits),A	;building a nibble of compatibility bit flags

LE665:			RR		C
			DJNZ		LE65B

			BIT.S		4,(IX +PD_Compatibility_Bits)
			RET.L		Z				;no need to set the other bits if bit 4 is set

			SET.S		6,(IX +PD_Compatibility_Bits)
			SET.S		5,(IX +PD_Compatibility_Bits)
			RET.L


;	Parse Command Tail

ParseCmdTail.ADL:
			LD.SIS		DE,(NextCharAdr & %FFFF)	;end proc tail
			LD		A,E				;low byte into A
			LD		HL,CommandTail			;point process q
			SUB		A,L				;A = A-1
			LD		B,A				;save in B
			LD		A,128				;next 128
			SUB		A,B				;A = A-B

			LD		BC,PD_DMA			;final link index
			LD.SIS		HL,(PDadr & %FFFF)		;point to PD
			ADD.S		HL,BC

			LD.S		HL,(HL)

			PUSH		HL

			INC.S		HL

			LD		B,A				;B = number of characters to process
			CALL.IL		MakeBuffUcase.ADL

			POP		HL
			PUSH		HL

			INC.S		HL
			LD		BC,257

			SUB		A,A				;look for first 00
			CPIR.S

			SUB		A,C				;byte count is in A
		
			POP		HL
			LD.S		(HL),A

			INC.S		HL
			LD.SIS		(PCB & %FFFF),HL
			LD		DE,92
			LD.SIS		HL,(ProcBasePage & %FFFF)
			ADD		HL,DE
			LD.SIS		(PCB +2 & %FFFF),HL

			LD		IY,PCB
			CALL.IL		ParseFileName.ADL		;go directly to BNKXDOS

			LD.SIS		(NextCharAdr & %FFFF),HL
			INC.S		HL
			LD		A,H
			OR		A,L
			RET.L		Z


;	valid first file name in command tail

			LD.SIS		HL,(ProcBasePage & %FFFF)
			LD		DE,81
			ADD		HL,DE
			EX		DE,HL

			LD.SIS		HL,(PCB +2 & %FFFF)
			LD		BC,24
			ADD		HL,BC

			LD		C,3
			LDIR.S

			LD.SIS		HL,(NextCharAdr & %FFFF)
			LD		A,H
			OR		A,L
			JR		NZ,Parse2ndFname.ADL

			LD.SIS		HL,(PCB +2 & %FFFF)
			LD		DE,16
			ADD		HL,DE
			LD.S		(HL),00
			INC.S		HL
			LD.S		(HL),' '
			RET.L


;	Parse second file name in command tail

Parse2ndFname.ADL:
			INC.S		HL
			LD.SIS		(PCB & %FFFF),HL

			LD		HL,ParseCliBuffer
			LD.SIS		(PCB +2 & %FFFF),HL
	;		LD		BC,PCB
			LD		IY,PCB
			CALL.IL		ParseFileName.ADL

			INC.S		HL
			LD		A,H
			OR		A,L
			RET.L		Z

			LD		B,16
			LD		DE,108
			LD.SIS		HL,(ProcBasePage & %FFFF)
			ADD		HL,DE
			LD		DE,ParseCliBuffer
			CALL.IL		MakeBuffUcase.ADL

			LD.SIS		HL,(ProcBasePage & %FFFF)
			LD		BC,84
			ADD		HL,BC

			EX		DE,HL
			LD		HL,ParseCliBuffer +24

			LD		C,3
			LDIR.S
			RET.L

Load_User_App.ADL:
			LD.SIS		A,(ProtoFCB & %FFFF)
			OR		A,A
			JR		NZ,$F

			LD.SIS		A,(DefaultDrive & %FFFF)
			INC		A

$$:			ADD		'A' -1
			LD		C,A
			CALL.IL		ConsoleOutput.ADL

			LD		C,':'
			CALL.IL		ConsoleOutput.ADL

			LD		B,11
			LD		HL,ProtoFCB +1

LD357:			LD		A,B
			CP		3
			JR		NZ,$F

			PUSH		BC
			PUSH		HL
			LD		C,'.'
			CALL.IL		ConsoleOutput.ADL

			POP		HL
			POP		BC

$$:			LDsil		C,(HL)
	
			RES		7,C

			INC.S		HL
			PUSH		BC
			PUSH		HL
			CALL.IL		ConsoleOutput.ADL

			POP		HL
			POP		BC
			DJNZ		LD357

			LD.SIS		A,(ProtoFCB +8 & %FFFF)
			BIT		7,A
			JR		NZ,LD388

			LD.SIS		A,(DiskSelect & %FFFF)
			LD		HL,CliPD +PD_Drive_User		;was CliSelectUser
			CP.S		A,(HL)
			JR		Z,$F

LD388:			LD		BC,UserMess
			CALL.IL		PrintStringOut.ADL
$$:
			CALL.IL		CRLFtoConsole.ADL

;LD391:		LD	A,(CliPD +PD_MemSeg)			;was CliMemSeg
;		LD	HL,SystemFlags +45
;		LD	BC,52
;		INC	A

;LD39B:		ADD	HL,BC
;		DEC	A
;		JR	NZ,LD39B
;LD391:

;	this is where the Process Descriptor for the User Bank app is assigned a location in Common memory
;	It now loads COM applications in 16 128 byte records or 2048 bytes at a time using Multi-sector I/O

			LD		HL,PD_table			;SystemFlags +45  ;base of RAM available
			LD		E,PDsize			;size of a PD

			LD.SIS		A,(CliPD +PD_MemSeg & %FFFF)	;was CliMemSeg
			DEC		A
			LD		D,A
			MLT		DE				;Upper byte of DE resets to 00
			ADD.S		HL,DE
		
			LD.SIS		(PDadr & %FFFF),HL
			CALL.IL		Dispatcher.ADL			;go do a Dispatch as a way to switch to the User Bank

			CALL.IL		PDinit.ADL			;only CALL to PDinit

			LD		DE,0100h
			LD.SIS		HL,(ProcBasePage & %FFFF)
			ADD		HL,DE
			LD.SIS		(TPAbaseAdress & %FFFF),HL

			LD.SIS		A,(MemDescriptor +1 & %FFFF)
			LD		D,A
			LD		E,00
			LD.SIS		HL,(ProcBasePage & %FFFF)
			ADD		HL,DE
			LD.SIS		(TPAtopAddress & %FFFF),HL
LD3F0:
			LD		C,44				;set Multi-sector count to the max: 16
			LD		E,16
			CALL.IS		Xbdos.Z80 & %FFFF

			LD.SIS		DE,(TPAbaseAdress & %FFFF)
			LD.SIS		HL,(TPAtopAddress & %FFFF)

			CP		A,A
			SBC		HL,DE
			JR		NZ,LD414			;branch if TPAbaseAddress /= to TPAtopAddress

			LD		DE,ParseCliBuffer
			LD		C,26				;SetDma
			CALL.IS		Xbdos.Z80 & %FFFF

			LD		C,44				;set Multi-sector count back to one
			LD		E,1
			CALL.IS		Xbdos.Z80 & %FFFF

			LD		DE,ProtoFCB
			LD		C,20				;ReadSeq
			CALL.IS		Xbdos.Z80 & %FFFF

			DEC		A
			JR		Z,LD435

			JP		LD4A8				;.COM app failed to load due to file read error


LD414:			LD		HL,128	*16			;3 2048K at a time
			ADD		HL,DE				;1
			LD.SIS		(TPAbaseAdress & %FFFF),HL	;5 increment the DMA address by 16 CP/M records

			LD		C,26				;SetDma
			CALL.IS		Xbdos.Z80 & %FFFF

			LD		DE,ProtoFCB
			LD		C,20				;Read Sequential
			CALL.IS		Xbdos.Z80 & %FFFF

			OR		A,A
			JR		Z,LD3F0				;loop back to read one more record

			CP		A,01
			JR		Z,LD435

			CP		A,0FFh
			JP		NZ,LD4A8			;.COM app failed to load due to file read error

			LD		C,44				;set Multi-sector count back to one
			LD		E,1
			CALL.IS		Xbdos.Z80 & %FFFF

			LD		B,A
			CALL.IL		TestCliAbort.ADL

;			DJNZ		LD4A8				;too  far away
			DEC		B
			JP		NZ,LD4A8

LD435:
			CALL.IL		FreeAllDrives.ADL

			LD		B,50
			LD		DE,80
			LD.SIS		HL,(ProcBasePage & %FFFF)
			ADD		HL,DE
			LD		DE,TfcbDefault
			CALL.IL		MakeBuffUcase.ADL

			LD.SIS		HL,(ProcBasePage & %FFFF)
			LD		DE,80
			ADD		HL,DE
			LD.SIS		A,(Drive & %FFFF)
			LD.S		(HL),A
			LD.SIS		HL,(NextCharAdr & %FFFF)
			LD		A,H
			OR		A,L
			CALL.IL		NZ,ParseCmdTail.ADL		;this is the only CALL to ParseCmdTail

			CALL.IL		SetupBasePage.ADL		;this is the only CALL to SetupBasePage

			DI
			CALL.IL		TestCliAbort.ADL

			LD.SIS		DE,(PDadr & %FFFF)
			LD		HL,PD_List_Console
			ADD		HL,DE
			LD.S		A,(HL)
			PUSH		AF
			AND		0Fh
			LD		C,A
			LD		B,00
			LD		HL,ConAttachTable
			ADD.S		HL,BC
			ADD.S		HL,BC

			LD.S		(HL),DE

			POP		AF
			AND		A,0F0h
			RRCA
			RRCA
			RRCA
			RRCA
			LD		C,A
			LD		HL,ListAttachTable
			ADD.S		HL,BC
			ADD.S		HL,BC
			LD		BC,CliPD

	;		LD.S		A,(HL)
	;		CP		C
	;		JR		NZ,LD49E

	;		INC.S		HL
	;		LD.S		A,(HL)
	;		CP		B
	;		JR		NZ,LD49E

;		LD	(HL),D
	;		DEC.S		HL
;		LD	(HL),E

			LD.S		HL,(HL)
			CP		A,A
			SBC.S		HL,BC
			JR		NZ,LD49E

			LD.S		(HL),DE

LD49E:			LD		A,0FFh
			LD.SIS		(CliPD +PD_MemSeg & %FFFF),A	;was CliMemSeg
			LD		C,144				;Create Process
			JP		Xdos.ADL


LD4A8:			LD		BC,PrgLdErrMess

LD4AB:			PUSH		BC
			LD		IY,MemDescriptor

			CALL.IL		DoMemoryFree			;release the memory bank

			LD		A,0FFh
			LD.SIS		(CliPD +PD_MemSeg & %FFFF),A	;was CliMemSeg
			POP		BC
			JR		MessageAndFree.ADL


TestCliAbort.ADL:	LD		HL,CliPD +PD_name_6		;was CliAbort
			BIT.S		7,(HL)
			RET.L		Z

			RES.S		7,(HL)


			INC		SP
			POP		HL				;dispose of coded return address
			EI

			LD		BC,CliAbortMess
			JR		LD4AB



;	Test_Chain.ADL is CALLed, but returns to CALLer only if ChainSeg is False

Test_Chain.ADL:
			LD.SIS		A,(ChainSeg & %FFFF)
			INC		A
			RET.L		Z				;if ChainSeg is FF (false), exit now

		INC		SP
		POP		HL				;dispose of coded return address

			DEC		A				;put the Bank number back the way it was before the above test
			ADD		A,A
			ADD		A,A				;multiply the Bank # by 2
			LD		HL,MemSegTable +2		;start with byte 2 that indcates whether Bank is allocated or not
			ADD		A,L
			LD		L,A
			LD		A,00				;*
			ADC		A,H
			LD		H,A				;HL = indexed into MemSegTable according to Bank # from ChainSeg

			SET.S		7,(HL)				;mark the Bank as allocated

			DEC.S		HL
			DEC.S		HL				;make HL point to the first byte of this entry in MemSegTable
			LD		E,4				;4 bytes to copy
LD4E6:
			LD.S		A,(HL)
			LD.S		(BC),A
			INC.S		HL
			INC.S		BC
			DEC		E
			JR		NZ,LD4E6			;loop until all four bytes are copied


		;copy ChainSeg to CliPD.PD_MemSeg and get the dispatcher to switch to that Bank

			LD.SIS		A,(ChainSeg & %FFFF)
			DI
			LD.SIS		(CliPD +PD_MemSeg & %FFFF),A		;this is the User Bank. Cli sets its own MemSeg and does a Dispatch to switch banks was CliMemSeg

			CALL.IL		Dispatcher.ADL

			JP		Load_User_App.ADL


;	create process with absolute memory request

CreatProcAbs.ADL:	LD		IY,MemDescriptor
			LD.S		(IY +MD_Base),00

			CALL.IL		Test_Chain.ADL			;if Test_Chain.ADL returns, then pointer to MemDescriptor

			CALL.IL		DoAbsMemReq

;		OR	A,
;		JR	NZ,LD51A
;		LD	A,(MemDescriptor)

			OR		A,A
			JP		Z,Load_User_App.ADL

			LD		BC,AbsTPAmess


;	print message and free drive

MessageAndFree.ADL:
			CALL.IL		CRLFprintB.ADL


;	release all drives

FreeAllDrives.ADL:	LD		BC,CliPD			;CLi process descriptor
			CALL.IS		RemoveFiles.Z80 & %FFFF

			LD		C,39				;FreeDrive
			LD		DE,0FFFFh
			CALL.IS		Xbdos.Z80 & %FFFF		;go to RESBDOS

			LD		HL,0000
			LD.SIS		(CliPD +PD_Drives_Accessed & %FFFF),HL	;was CliPDcnt
			RET.L


;	print want blank file type

WantBlankFile:		LD		BC,BlankFileMess
			JR		MessageAndFree.ADL


OpenProtoFCB.ADL:	LD		DE,ProtoFCB
			LD		C,15				;OpenFile
			CALL.IS		Xbdos.Z80 & %FFFF

			INC		A
			JR		NZ,LD59F

			LD		A,H
			OR		A,A
			RET.L		Z

			INC		SP
			POP		HL				;swallow coded return address

			RET.L

LD59F:
			LD.SIS		A,(NotSysPass & %FFFF)
			OR		A,A
			RET.L		NZ


			LD		HL,ProtoFCB +10
			BIT.S		7,(HL)
			RET.L



;	This is CALLed from the Cli process

FileLoadExecute.ADL:	LD		A,0FFh
			LD.SIS		(NotSysPass & %FFFF),A

			LD		DE,ParseCliBuffer
			LD		C,26				;SetDma
			CALL.IS		Xbdos.Z80 & %FFFF

			LD		B,8
			LD		DE,ProtoFCB +16

			LD.SIS		IY,ProtoFCB & %FFFF
	;		LEA		DE,IY +16

			LD		HL,ParseCliBuffer
			CALL.IL		MakeBuffUcase.ADL


			LD		A,' '
			CP.S		A,(IY +9)			;ProtoFCB +9

			LEA		HL,IY +9
			JR		NZ,WantBlankFile
LD5CB:
			SET.S		7,(IY +6)


;		setup for a COM load

			LD		DE,'O' shl 8 | 'C'		; ascii "CO"  ProtoFCB +9
			LD.S		(IY +9),DE
			LD.S		(IY +11),'M'

			SUB		A,A
			OR.S		A,(IY +0)
			JR		NZ,SkipSettingSystemDrive	;test if drive was specified in command line

			LD.S		(IY +0), SystemDrive		;defined in OSOPTS.EQU	-force to drive F at ProtoFCB
SkipSettingSystemDrive:
			CALL.IL		OpenProtoFCB.ADL

			JP		NZ,CreatProcAbs.ADL		;continue this subroutine CALL at CreatProcAbs

			LD.SIS		A,(NotSysPass & %FFFF)
			OR		A,A
			JR		NZ,LD614

			LD.SIS		A,(CliPD +PD_Drive_User & %FFFF);was CliSelectUser
			AND		0Fh
			JR		Z,ShowNoCommand

			LD		C,32				;GetSetUsr
			LD		E,00
			CALL.IS		Xbdos.Z80 & %FFFF

			JR		LD5CB

LD614:
			LD.SIS		A,(Drive & %FFFF)
			OR		A,A
			JR		NZ,ShowNoCommand

	if	UseSystemDrive
			LD.SIS		HL,(SystemDriveAdr & %FFFF)
			LD.S		A,(HL)
			OR		A,A
			JR		Z,ShowNoCommand
	endif
			LD		B,A
			LD.SIS		A,(DefaultDrive & %FFFF)
			INC		A
			CP.S		A,(HL)
			LD		A,B
			JR		Z,ShowNoCommand

			LD		HL,ProtoFCB
			CP.S		A,(HL)
			LD.S		(HL),A
			JR		Z,ShowNoCommand

			SUB		A,A
			LD.SIS		(NotSysPass & %FFFF),A

			LD		A,B
			LD.SIS		(Drive & %FFFF),A
			JP		LD5CB


;	show not effective command line

ShowNoCommand:		LD		HL,ProtoFCB +9			;end of command entry
BackLoop:
			DEC.S		HL				;point back into name
			LD.S		A,(HL)				;get character
			CP		' '				;see if blank
			JR		Z,BackLoop			;if so go back more

			INC.S		HL				;else move up
			LD.S		(HL),'?'			;show we don't know
			INC.S		HL				;move up
			LD.S		(HL),'$'				;end of string
			LD		BC,ProtoFCB +1			;this is now a message, print it as "command?"

			CALL.IL		MessageAndFree.ADL		;test to free memory

			LD.SIS		A,(ChainSeg & %FFFF)
			INC		A
			RET.L		Z

			LD		IY,MemDescriptor
			JP		DoMemoryFree


QueueMessage.ADL:	LD		B,8
			LD		HL,CuspUQCB +4
			LD		DE,ProtoFCB +1
			CALL.IL		MakeBuffUcase.ADL

			LD		IY,CuspUQCB
			CALL.IL		DoOpenQueue

			OR		A,A
			LD		A,00
			RET.L		NZ

			LD		BC,MsgQuedMess
			CALL.IL		PrintStringOut.ADL		;for dayfile logging

			LD		B,8
			LD		HL,PnameAPB +1
			LD		DE,ProtoFCB +1
			CALL.IL		MakeBuffUcase.ADL

			LD		IY,PnameAPB
			CALL.IL		DoAssignConsole

			LD.SIS		HL,(NextCharAdr & %FFFF)
			LD		A,H
			OR		A,L
			JR		Z,LD6AD

			LD.SIS		DE,(NextCharAdr & %FFFF)
			LD		A,E
			INC		DE
			LD		HL,CommandTail
			SUB		A,L
			LD		B,A
			LD		A,80h
			SUB		A,B
			LD		B,A
			CALL.IL		MakeBuffUcase.ADL

			JR		LD6B2


LD6AD:			LD		HL,CommandTail
			LD.S		(HL),'M' -64

LD6B2:			LD		IY,CuspUQCB
			CALL.IL		DoConWriteQueue

			OR		A,A
			LD		BC,QueueFullMess
			CALL.IL		NZ,CRLFprintB.ADL

			LD		A,0FFh
			RET.L


	section		Common_Bank

;	Cli Process Descriptor

CliPD:			dw		TickPD & %FFFF
			db		00				;process status
			db		200	;199			;process priority -set to 200 per DRI source code or 199 per MP/M II Programmers Guide
			dw		Cli_SPS_top & %FFFF
			db		'c'| %80
			db		'l','i' | %80
			db		'  ',' ' | %80
			db		' ',' ' | %80			;was CliAbort:
			db		00				;console attached to this process CliConsole:
			db		00				;process memory section was CliMemSeg
			ds		2				;"Dparam" or "b"
			ds		2				;Thread
			dw		ParseCliBuffer & %FFFF		;DMA
			db		00				;drive/user was CliSelectUser
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent	was CliPDcnt:
			ds		12				;registers AF,BC and DE		
			dw24		CliPD				;at birth, IX points to this PD for convenience
			ds		3				;IY
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Cli_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'

			ds		48				;SPS stack area
Cli_SPS_top:

	section		System_Bank

			ds		45				;SPL stack area
Cli_SPL_top:		db		03
			dw24		CliProcessEntry


	section		Common_Bank

;	Cli Queue Control Block

CliQCB:			dw		0000				;queue link
			db		'CliQ    '
			dw		129				;message length
			dw		0001				;number of messages
			dw		0000				;dqph
			dw		0000				;nqph
			dw		0000				;mh
			dw		0000				;mt
			dw		0000				;bh
			ds		131				;buffer


;	CliQ User Queue Control Block

CliQ:			dw		CliQCB & %FFFF
			dw		DiskSelect & %FFFF

PCB:			ds		2				;field address
			ds		2				;FCB address

DiskSelect:		ds		1
Console:		ds		1
CommandTail:		ds		127

ProtoFCB:		db		00				;et
			db		'           '			;filename ... appears to be initialized to spaces for DRI fix
			db		00				;ex
			dw		0000				;nu
			db		00				;rc
			ds		16				;dm
			db		00				;nr

CuspUQCB:		dw		0000
			dw		DiskSelect & %FFFF
			db		'$$$$$$$$'

NextCharAdr:		ds		2


;	Memory Descriptor

MemDescriptor:		db		00				;base
			db		00				;size
			db		00				;attribute
			db		00				;bank


;	CLI.ASM RAM defines

ParseCliBuffer:		ds		128
PnameAPB:		db		00				;console Assignment Parameter Block
			db		'        '
			db		00

PDadr:			ds		2
TPAbaseAdress:		ds		2
TPAtopAddress:		ds		2
			ds		1				;was PRLflag
Drive:			db		00
DefaultDrive:		db		00
NotSysPass:		db		00
ChainSeg:		db		00
ProcBasePage:		dw		0000



	section		System_Bank

;	Cli Process begins here
;	As a Z80 process, this process needs to execute in Common Bank since it switches in User Banks in prepping application programs
;	But as an ADL mode process,it can reside in the System Bank while correctly addressing anything in both Common and User Banks


CliProcessEntry:	LD		IY,CliQCB
			CALL.IL		DoMakeQueue

CliLoop:		LD		IY,CliQ
			CALL.IL		DoReadQueue			;give up the CPU until the Send Cli Function is CALLed and writes a message to this queue


;	Another process, normally a TMP process wrote a message to the CliQ using system call 150, Send Cli Command

			LD		HL,CliPD +PD_name_6		;CliAbort
			RES.S		7,(HL)				;PnameAPB (0)

			LD.SIS		A,(Console & %FFFF)
			LD.SIS		(CliPD +PD_List_Console),A	;take the console number in the UQCB and insert into CliPD's console 

			AND		A,%0F				;mask off the printer
			LD.SIS		(PnameAPB & %FFFF),A		;was AssignParmBlk

			LD		C,162				;Conditional Attach Console
			CALL.IL		Xdos.ADL			;test for Console attached to Cli

			OR		A,A
			JP		NZ,LD7B6			;ignore request of Console not attached to Cli

			LD		A,%FF
			LD.SIS		(ChainSeg & %FFFF),A		;flagged False

			LD		HL,CommandTail
			LD.S		A,(HL)
			OR		A				;test for Chain function ?
			JR		NZ,LD72C

			INC		HL
			LD.S		A,(HL)
			LD.SIS		(ChainSeg & %FFFF),A		;ChainSeg = CommandTail (1)
			INC		HL
			LD		D,H
			LD		E,L
			DEC.S		DE
			DEC		DE
LD71F:
			LD.S		A,(HL)				;needed for test below
		;	LD.S	(DE),A
		;	INC.S	DE
		;	INC.S	HL
			LDI.S

			OR		A,A				;if a null, then
			JR		Z,LD72C

			CP		A,'M' -64
			JR		NZ,LD71F			;if a CR, then check the next location

LD72C:			LD		HL,Hour
			LD		B,3				;count 3 bytes for hours, minutes & seconds
LD739:
			LD.S		A,(HL)
			INC.S		HL

			PUSH		HL
			PUSH		BC
			PUSH		AF
			AND		A,%F0
			RRCA
			RRCA
			RRCA
			RRCA
			ADD		A,'0'
			LD		C,A
			CALL.IL		ConsoleOutput.ADL		;print to the screen the high nibble

			POP		AF
			AND		A,%0F
			ADD		A,'0'
			LD		C,A
			CALL.IL		ConsoleOutput.ADL		;and now the low nibble

			POP		BC

			LD		C,':'				;print out the colon as a separator
			DEC		B
			JR		NZ,LD75C			;if not done with the printing the complete time, skip the space ...can't use DJNZ due flags

			LD		C,' '

LD75C:			PUSH		BC
			PUSH		AF
			CALL.IL		ConsoleOutput.ADL

			POP		AF
			POP		BC
			POP		HL
			JR		NZ,LD739

LD767:			LD.SIS		A,(DiskSelect & %FFFF)		;was InitProcessHead
			LD.SIS		(CliPD +PD_Drive_User & %FFFF),A ;was CliSelectUser
			AND		A,%F0
			RRA
			RRA
			RRA
			RRA
			LD.SIS		(DefaultDrive & %FFFF),A

			LD		HL,CommandTail
			LD.SIS		(PCB & %FFFF),HL

			LD		HL,ProtoFCB
			LD.SIS		(PCB +2 & %FFFF),HL

			LD		IY,PCB
			CALL.IL		ParseFileName.ADL		;go directly to BNKXDOS

			LD.SIS		(NextCharAdr & %FFFF),HL
			INC.S		HL
			LD		A,H
			OR		A,L
			JR		Z,LD7B0				;fatal return status


;	legitimate queue or name was entered

			LD		HL,ProtoFCB +32
			LD.S		(HL),00
			LD.SIS		A,(ProtoFCB +26 & %FFFF)	;size of password
			OR		A,A
			JR		NZ,LD7AA

			LD.SIS		A,(ProtoFCB & %FFFF)
			LD.SIS		(Drive & %FFFF),A		;save explicit / default drive specification
			OR		A,A
			LD		A,00
			CALL.IL		Z,QueueMessage.ADL		;this is the only CALL to QueueMessage

			RRA
LD7AA:
			CALL.IL		NC,FileLoadExecute.ADL		;file is to be loaded and executed; this is the only CALL to FileLoadExecute

			JR		LD7B6


LD7B0:			LD		BC,BadEntryMess
			CALL.IL		CRLFprintB.ADL			;illegitimate queue or filename

LD7B6:			LD		IX,CliPD
			CALL.IL		DetachConsole			;requires IX -> CliPD

			LD		BC,CliPD
			CALL.IL		DetachList

			JP		CliLoop


	section		Common_Bank

TickPD:			dw		0000				;AttachPD & %FFFF
			db		00				;process status
			db		10				;process priority -set to 10 per DRI source code
			dw		Tick_SPS_top & %FFFF		;SPS -not used by this process
			db		'Tick    '			;name
			db		00				;console
			db		255				;Process memory section, set to FF since Tick is all ADL code
			ds		2				;Delay Parameter
			ds		2				;Thread
			ds		2				;DMA address
			ds		1				;drive/user
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF BC DE		
			dw24		TickPD				;at birth, IX points to this PD for convenience
			ds		3				;IY
			db		00				;PrintString Function 9 end-of-string delimeter
			db		00				;not currently used
			ds		2				;PD extension
			dw24		Tick_SPL_top			;SPL
			ds		4 * 3				;AF' BC' DE' HL'


	section		System_Bank

			ds		32
Tick_SPS_top:
			ds		45				;SPL stack area
Tick_SPL_top:		db		03				;at process life creation, 02 for Z80 mode, 03 for ADL
			dw24		TickEntry			;SPL and Entry address: use dw for Z80 mode

;		Tick

;	Tick wakes up when a hardware counter interrupt occurs to see if any Process is Delaying. Tick process executes entirely in ADL mode and its only XDOS CALL also executes entirely
;	in ADL mode. Tick doesn't execute in a Bank and doesn't use SPS at all.


	external	DelayClockState.24				;in XIOS

StopTicking:		SUB		A,A
			LD		(DelayClockState.24),A		;there are no more Processes downcounting, so shut down the clock and Flag wait

TickEntry:		LD		IX,TickPD
			LD		IYL,1
			CALL.IL		DoFlagWait

			CP		A,A
			SBC		HL,HL				;zero HL

			DI
			LD.SIS		IY,(DelayListRoot & %FFFF)
			LEA		DE,IY +0
			SBC		HL,DE
			JR		Z,StopTicking			;was TickEntry, list has no entries, so stop the clock and go to sleep

			DEC.S		(IY +PD_Delay_Parameter)	;7 low byte of Delay_Parameter
			JR		NZ,TickEntry			;3   10T  delay not zero, so come back when the timer has ticked

			SUB		A,A
			OR.S		A,(IY +PD_Delay_Parameter +1)	
			JR		Z,EndOfDelay			;middle byte is zero, it is the end of delay
			
			DEC.S		(IY +PD_Delay_Parameter +1)	;decrement the middle byte
			JR		TickEntry


;	otherwise, since we just downcounted to 0000, insert this process in the Ready list to wake it up. Follow this link to the next link

EndOfDelay:
			LD.S		IX,(IY +PD_Link)		;get to the next link on the Delay list by advancing from this PD's Delay link
			LD.SIS		(DelayListRoot & %FFFF),IX	;that PD is now at the head of the Delay list

			LD.SIS		HL,(DispReadyList & %FFFF)	;point to the PD at the top of the Dispatcher Ready list
			LD.S		(IY +PD_Link),HL		;the PD that was top of the Ready list is inserted into the current PD that finished delaying

			LD.SIS		(DispReadyList & %FFFF),IY	;the current PD is now at the head of the Dispatcher Ready list

			LEA		IY,IX +PD_Link

	;		LD		A,IYH
	;		OR		A,IYL				;test 16-bit delay parameter
			LEA		DE,IY+0

			CP		A,A				;clear CF
			SBC		HL,HL				;zero HL
			SBC		HL,DE				;test 24 bit delay parameter for 000000
			JR		Z,StopTicking			;the end of Delay List

;	NextDelayLink

			LD.S		BC,(IY +PD_Delay_Parameter)	;now check if (DelayListRoot).DelayParameter is 0000
	;		LD		A,B
	;		OR		A,C

			CP		A,A				;clear CF
			SBC		HL,HL				;zero HL
			SBC		HL,BC				;test for 000000
			JR		NZ,TickEntry			;still downcounting, so go wait for the next FlagSet

			JR		EndOfDelay			;IY has the end-of-link list marker ....so this is the end of Delay List ... suspend this process until needed again


;	Main XDOS Entry Point	-used by other system modules and user applications

;	Enter:		Always in ADL mode with a memory code on the stack ready for an RET.L
;			 C = System Call #
;			DE = passed parameters, if specified for the specific Function Call


	external		Xdos.ADL, XdosIX.ADL, ParseFileName.ADL

Xdos.ADL:		LD		IX,(ReadyListRoot.24)		;6

XdosIX.ADL:		LD		A,C				;arrive here if IX is already loaded with RLR
		;	CP		165				;Function 165 & above don't exist
		;	JR		NC,InvalidFuncReq		;uncomment if illegal CALLs are suspected

			SUB		A,104				;subtract out so that Function 110 is 00 for vector table indexing
			JR		C,DoRESBDOS			;Function call should have been sent to Xbdos (RESBDOS)

			INC.S		IY				;clear IY Upper byte
			LD		IYH,D
			LD		IYL,E				;passed paramters go in IY

			SBC		HL,HL				;2
			EX		DE,HL				;1
			LD		HL,XDOSvectorTable		;4

			LD		E,A				;1 XDOS Function # (adjusted) goes to E as an index	
			ADD		HL,DE				;1 vectors are 3 byte entries
			ADD		HL,DE				;1
			ADD		HL,DE				;1

			LD		HL,(HL)
			JP		(HL)				;enter service routine with  IX -> currently executing Process Descriptor, IY = passed parameters

DoRESBDOS:
			CALL.IS		Xbdos.Z80 & %FFFF		;switch to Z80 mode and vector to RESBDOS in Common Bank
			RET.L


XDOSvectorTable:	dw24		InvalidFuncReq			; Function 104 Set Date and Time -formerly done in BANKBDOS
			dw24		DoGetDate			; Function 105 Get Date and Time -formerly done in BANKBDOS
			dw24		InvalidFuncReq			; Function 106 Set Default Password -no longer any application for passwords: not implemented
			dw24		Function_107			; Function 107 Return Serial Numer
			dw24		InvalidFuncReq			; Function 108 Get / Set Program Return Code -from CP/M Plus
			dw24		InvalidFuncReq			; Function 109 Get Console Mode  -from CP/M Plus
			dw24		DoGetSetOutputDelimeter		; Function 110 Get / Set Output Delimeter -from CP/M Plus
			dw24		InvalidFuncReq			; Function 111 Print Block -from CP/M Plus, not implemented
			dw24		InvalidFuncReq			; Function 112 List Block -from CP/M Plus, not implemented
			dw24		InvalidFuncReq			; Function 113 Set OS Identity (between CP/M 2.2, MP/M 2.2, CP/M 3.1)
			dw24		InvalidFuncReq			; Function 114 not defined
			dw24		InvalidFuncReq			; Function 115 not defined
			dw24		InvalidFuncReq			; Function 116 not defined
			dw24		InvalidFuncReq			; Function 117 not defined
			dw24		InvalidFuncReq			; Function 118 not defined
			dw24		InvalidFuncReq			; Function 119 not defined
			dw24		InvalidFuncReq			; Function 120 not defined
			dw24		InvalidFuncReq			; Function 121 not defined
			dw24		InvalidFuncReq			; Function 122 not defined
			dw24		InvalidFuncReq			; Function 123 not defined
			dw24		InvalidFuncReq			; Function 124 not defined
			dw24		InvalidFuncReq			; Function 125 not defined
			dw24		InvalidFuncReq			; Function 126 not defined
			dw24		InvalidFuncReq			; Function 127 not defined
			dw24		DoAbsMemReq			; Function 128 Absolute Memory Request
			dw24		InvalidFuncReq			; Function 129 Relocatable Memory Request -not supported
			dw24		DoMemoryFree			; Function 130 Memory Free
			dw24		InvalidFuncReq			; Function 131 Poll Device -not supported
			dw24		DoFlagWait			; Function 132 Flag Wait
			dw24		DoFlagSet			; Function 133 Flag Set
			dw24		DoMakeQueue			; Function 134 Make Queue
			dw24		DoOpenQueue			; Function 135 Open Queue
			dw24		DoDeleteQueue			; Function 136 Delete Queue
			dw24		DoReadQueue			; Function 137 Read Queue
			dw24		DoConReadQueue			; Function 138 Conditional Read Queue
			dw24		DoWriteQueue			; Function 139 Write Queue
			dw24		DoConWriteQueue			; Function 140 Conditional Write Queue
			dw24		DoDelay				; Function 141 Delay
			dw24		DoDispatch			; Function 142 Dispatch
			dw24		DoTerminate			; Function 143 Terminate Process
			dw24		DoCreate			; Function 144 Create Process
			dw24		DoPriority			; Function 145 Set Priority
			dw24		DoConsoleAttach			; Function 146 Attach Console
			dw24		DoConsoleDetach			; Function 147 Detach Console
			dw24		DoSetConsole			; Function 148 Set Console
			dw24		DoAssignConsole			; Function 149 Assign Console
			dw24		DoSendCli			; Function 150 Send CLI Command
			dw24		InvalidFuncReq			; Function 151 Call Resident System Process -not implemented			
			dw24		ParseFileName.ADL		; Function 152 Parse Filename -vector directly to BNKXDOS
			dw24		DoGetConsoleNumber		; Function 153 Get Console Number
			dw24		DoGetSysDataAdd			; Function 154 Get System Data Address
			dw24		DoGetDate			; Function 155 Get Date and Time
			dw24		DoReturnPDA			; Function 156 Return Process Descriptor Address
			dw24		DoAbortSpecProc			; Function 157 Abort Specified Process -needs a lot of work. ABORT.COM is probably the only use for it
			dw24		DoAttachList			; Function 158 Attach List Device
			dw24		DoDetachList			; Function 159 Detach List Device
			dw24		DoSetList			; Function 160 Set List Device
			dw24		DoConAttachList			; Function 161 Conditional Attach List Device
			dw24		DoConAttachCon			; Function 162 Conditional Attach Console
			dw24		DoGetVersion			; Function 163 Return MP/M Version Number
			dw24		DoGetListNum			; Function 164 Get List Number


InvalidFuncReq:		LD		HL,%FFFF
			LD		A,L
			RET.L


;	Function 107	Return Sertial Number


Function_107:		LD		DE,SystemData +182		;return with a pointer to a 6 byte field in the System Data Page
			RET.L


;	Function 110	Get / Set Output Delimiter		added to MP/M, defined in CP/M Plus

;	This function allows an application to set and or interrogate the String Delimeter for Function 9 Print String. Function 144 Create Process sets it to the standard default value of "$"

DoGetSetOutputDelimeter:LD		A,IYH
			AND		A,IYL
			INC		A				;test for passed paramter value = FFFF
			JR		Z,ReturnWithOutputDelimeter

			LD		E,IYL
			LD.S		(IX +PD_String_Delimeter),E	;set new user app-specified String Delimter in Process Descriptor
			RET.L

ReturnWithOutputDelimeter:
			LD.S		A,(IX +PD_String_Delimeter)
			RET.L


;	Function 141	Delay

	public		DoDelay

DoDelay:		DI
			LD		(DispatchParameters.24),IY	;24-bits accepted here. ready for 24-bits to be implemented in in Tick process
			LD.S		(IX +PD_Status),Delaying
			JP		Dispatcher.ADL


;	Function 142	Dispatch

DoDispatch:		DI
			LD.S		(IX +PD_Status),Dispatch
			JP		Dispatcher.ADL


;	Function 143	Terminate Process

DoTerminate:		DI
			PUSH		IX
			PUSH		IY
			CALL.IL		ReleaseMX

			EI
			LD		C,48				;FlushBuffers
			CALL.IS		Xbdos.Z80 & %FFFF

			POP		IY
			POP		IX

			DI
			LD		(DispatchParameters.24),IY
			LD.S		(IX +PD_Status),Terminate
			JP		Dispatcher.ADL


;	Function 144	Create Process or Processes

;	Enter:	IY	-> passsed parameter of new PD being created (calling it PDnew here)

;	A submitted PD can be linked to another PD so that multiple processes are created with just one system call. The last PD needs to have its PD_Link set to 0000

DoCreate:		DI
			LD.SIS		DE,(ThreadRoot & %FFFF)		;DE = old ThreadRoot
			LD.SIS		BC,(DispReadyList & %FFFF)	;BC = old DspRdyList

			LD.SIS		(DispReadyList & %FFFF),IY	;store this new PD in Dispatch Ready List
			LD.SIS		(ThreadRoot & %FFFF),IY		;and as the root of PD Thread

NextPD:			AND		A,A
			SBC		HL,HL				;zero out HL
			LD.S		(IY +PD_Drives_Accessed),HL	;set Drives A through P as not accessed

			INC		HL
			LD.S		(IY +PD_MultiSec_Count),HL	;set default Multi-Sector Count to 1 and PD Count to 00
			LD.S		(IY +PD_String_Delimeter),'$'	;set default Print String delimter to $
			LD.S		HL,(IY +PD_Link)		;HL = PDnew.Link
			LD		A,L
			OR		A,H
			JR		Z,Listend			;pick up this new PD's PD Link and check for zero (end of linked list)

			LD.S		(IY +PD_Thread),HL		;since PDnew has a Link, move it to PDnew.Thread

			LD.S		IY,(IY +PD_Link)		;this one instruction advances to the next link
			JR		NextPD

Listend:
			LD.S		(IY +PD_Thread),DE		;old ThreadRoot
			LD.S		(IY +PD_Link),BC		;old DispReadyList
			JP		Dispatcher.ADL			;this will immediately hand over the CPU to this new process


;	Function 145	Set Priority

DoPriority:		DI
			LD		(DispatchParameters.24),IY
			LD.S		(IX +PD_Status),Set_Priority
			JP		Dispatcher.ADL


;	Function 146	Attach Console

DoConsoleAttach:	DI
			LD.S		(IX +PD_Status),Attach_Console
			JP		Dispatcher.ADL


;	Function 147	Detach Console

DoConsoleDetach:	DI
			LD.S		(IX +PD_Status),Detach_Console
			JP		Dispatcher.ADL


;	Function 148	Set Console

DoSetConsole:		DI
			LD		(DispatchParameters.24),IY
			LD.S		(IX +PD_Status),Set_Console
			JP		Dispatcher.ADL


;	Function 150	Send CLI Command

;	Send user-entered text string as a message to the Cli process. Cli is the User Application executer. Most often CALLed from a TMP process. Cli interprets the meaning of a command line.
;	Protected RAM space is made on the stack for a pointer to CliQCB, This is probably because it needs to be a snapshot of CliQCB since it probably changes as a result usng WriteQueue

DoSendCli:
			PUSH.S		IY				;push the address of the Cli Command structure on the 16-bit stack

			LD		HL,CliQCB
			PUSH.S		HL				;push the address of the Cli Queue Control block on the same stack

			LD		IY,000000
			ADD.S		IY,SP				;make IY -> CliQCB on the stack (makes this Function 150 re-entrant)

			CALL.IL		DoWriteQueue

			POP.S		HL
			POP.S		HL				;no longer needed; remove from SPS

			JP		Dispatcher.ADL			;this will unsuspend the Cli process and it will take the next steps in preparing a COM aplication for execution


;	Function 153	Get Console Number	Return:	A = Console Number

DoGetConsoleNumber:	LD		A,%0F
			AND.S		A,(IX +PD_List_Console)
			RET.L


;	Function 154	Get System Data Address		Return	HL = -> System Data Address

DoGetSysDataAdd:	LD		HL,SystemDataPage		;24-bit address returned ...Upper byte for now points to System Bank
			RET.L


;	Function 155	Get Date and Time	Enter	IY -> TOD 5 bytes

DoGetDate:		LD		HL,Date
			LEA		DE,IY +0
			LD		BC,5
			LDIR.S
			RET.L


;	Function 156	Return Process Descriptor Address	Return	HL = -> Process Descriptor

DoReturnPDA:		LEA		HL,IX +0			;copy RLR from IX into HL
			RET.L


;	Function 157	Abort Specified Process		Enter:	DE -> Abort Parameter Block	Return:	A = Return Code	(DE moved to BC by XDOS entry)
;	Not used by XDOS, RESBDOS or BNKBDOS. Probably only by a DRI app, such as ABORT.COM
;	Enter: IY -> Abort Parameter Block of process to be aborted

;APTPB structure:	ds		2	;PDadddress if KNOWN, otherwise must be set to 0000
;			ds		1	;Termination Code, 00 = only user process to be deleted,  FF = terminate unconditionally
;			ds		1	;conditional memory free
;			ds		8	;process name REQUIRED
;			ds		1	;console nbeing used by process to be terminated REQUIRED


DoAbortSpecProc:
			LD.S		A,(IY +0)
			CP.S		A,(IY +1)			;test for PD Address present

			LD.S		L,(IY +2)			;Termination Code
			LD.S		H,(IY +3)			;conditional memory free

			DI
			LD		(DispatchParameters.24),HL	;store termination and memory codes at DispatchParameters
			LD		(TerminateParameters.24),HL	;store termination and memory codes at TerminateParameters
			JR		NZ,LDA66			;fall through if PD -> = 0000

			LD.SIS		IY,(ThreadRoot & %FFFF)
			LEA		DE,IY +0			;put another copy in DE

LDA2B:			PUSH		BC
			LD		HL,6
			ADD.S		HL,DE
			PUSH		HL
			LD		L,8

LDA33:			EX		(SP),HL
			LD.S		A,(BC)
			SUB.SIL		A,(HL)

			INC.S		BC
			INC.S		HL
			JR		Z,LDA45

			AND		A,%7F
			JR		Z,LDA45

			POP		HL
			POP		BC
			JR		LDA56


LDA45:			EX		(SP),HL
			DEC		L
			JR		NZ,LDA33

			EX		(SP),HL
			LD.S		A,(BC)
			LD		B,A
			LD.S		A,(HL)
			AND		0Fh
			CP		A,B
			POP		HL
			POP		BC
			JR		Z,LDA66
LDA56:
			LD.S		DE,(IY +PD_Thread)

			PUSH		DE
			POP		IY				;update IY with the next link in the process list thread

			LD		A,D
			OR		A,E
			JR		NZ,LDA2B

LDA62:			EI
			LD		A,%FF				;Return Code
			RET.L

LDA90:
			SET.S		7,(IY +PD_name_6)		;log that an attempt abort while Name(1) or Name(7) was Set
			JR		LDA62

LDA66:
			BIT.S		7,(IY +PD_name_7)
			JR		NZ,LDA90			;jump if No Abort bit is set

			BIT.S		7,(IY +PD_name_1)
			JR		Z,LDA96				;jump if In BDOS flag is clear

			SET.S		7,(IY +PD_name_6)		;log that an attempt abort while Name(1) or Name(7) was Set
			SET.S		7,(IY +PD_name_2)		;disallow stack swaps

			SUB		A,A
			LD.S		(IY+PD_Priority),A		;set the priority to zero (highest)
			EI
			RET.L

LDA96:
			LD.SIS		HL,(ReadyListRoot & %FFFF)
			LD		A,E
			CP		A,L
			JR		NZ,Abort__16

			LD		A,D
			CP		A,H
			JR		NZ,Abort__16

			INC.S		HL
			INC.S		HL
			LD.S		(HL),Terminate			;set PD status to terminate
			RET.L


Abort__16:		LD		BC,SetupAbort 	;& %FFFF
			PUSH		BC				;load up SetupAbort on stack as a return address
	comment	"
			LD		HL,02
			ADD.S		HL,DE
			LD		BC,000000
			LDsil		C,(HL)

			LD		HL,AbortDispTbl	; & %FFFF
			ADD		HL,BC
			ADD		HL,BC
			LD		HL,(HL)
			JP		(HL)
	"

			LD		HL,02
			ADD.S		HL,DE
			LD		B,00
			LDsil		C,(HL)

			LD		HL,AbortDispTbl	; & %FFFF
			ADD		HL,BC
			ADD		HL,BC
			LD		HL,(HL)
			JP		(HL)


AbortDispTbl:		dw		AbortRun		; 0 = Ready to Run
			dw		AbortQueue		; 1 = Dequeue
			dw		AbortQueue		; 2 = Enqueue
			dw		AbortPoll		; 3 = Poll
			dw		AbortFlagWait		; 4 = Flag Wait
			dw		AbortDelay		; 5 = Delay
			dw		AbortSwap		; 6 = Swap
			dw		AbortRun		; 7 = Terminate
			dw		AbortRun		; 8 = Set Priority
			dw		AbortRun		; 9 = Dispatch
			dw		AbortConsole		;10 = Attach Console
			dw		AbortRun		;11 = Detach Console
			dw		AbortConsole		;12 = Set Console
			dw		AbortList		;13 = Attach List
			dw		AbortRun		;14 = Detach List

TerminateParameters.24:	dw		0000


AbortRun:	POP		HL			;discard return address
		EX		DE,HL			;NEW: move the PD pointer in DE to HL for entry into ProcReady
		JP		ProcReady		;no action, simply setup to abort


AbortQueue:	LD		BC,QueueListRoot

AbortQueueLoop:
		LD.S		A,(BC)
		LD		L,A
		INC.S		BC
		LD.S		A,(BC)
		LD		H,A
		OR		L
		RET		Z			;not de-queueing or en-queueing

		PUSH		HL
		LD		BC,14
		ADD.S		HL,BC
		LD		B,H
		LD		C,L
		PUSH		BC
		CALL		DeleteProcess

		POP		BC
		POP		HL
		RET		C			;return if de-queueing & removed

		PUSH		HL
		INC		BC
		INC		BC
		CALL		3

		POP		BC
		RET		C

		JR		AbortQueueLoop

AbortPoll:	JR		$				;should never get here

AbortFlagWait:	LD		C,NumOfFlags +1
		LD		HL,SystemFlags -1		;point to NumOfFlags

AbortFlagWaitLp:INC		HL
		DEC		C
		RET		Z

		LD		A,E
		CP		(HL)
		INC		HL
		JR		NZ,AbortFlagWaitLp

		LD		A,D
		CP		(HL)
		JR		NZ,AbortFlagWaitLp

		LD		(HL),0FFh
		DEC		HL
		LD		(HL),0FFh
		RET


AbortDelay:	LD		BC,DelayListRoot
		JP		DeleteProcess

AbortSwap:	JR		$				;should never get here


AbortConsole:	LD		L,16
		INC		L
		LD		BC,ConsoleQueue

AbortConsoleLp:	DEC		L
		RET		Z

		PUSH		BC
		PUSH		HL
		CALL		DeleteProcess

		POP		HL
		POP		BC
		INC		BC
		INC		BC
		JR		NC,AbortConsoleLp

		RET


AbortList:	LD		L,16
		INC		L
		LD		BC,ListQueue

AbortListLp:	DEC		L
		RET		Z

		PUSH		BC
		PUSH		HL
		CALL		DeleteProcess

		POP		HL
		POP		BC
		INC		BC
		INC		BC
		JR		NC,AbortListLp

		RET


;	put PD on Dispatcher Ready List		Enter:	DE = PD to insert


SetupAbort:	LD.SIS		HL,(DispReadyList & %FFFF)
		LD.S		(HL),DE
		LD.SIS		(DispReadyList & %FFFF),HL	;and set DisReadyList = new PD


;	compute process return address location in stack and fill in with abort code

;	Enter:	HL -> PD

ProcReady:	EX	DE,HL
		LD	IYL,E
		LD	IYH,D

		LD.S		(IY +PD_Priority),00	;set the prority to 0 (highest)
		SET.S		7,(IY +PD_name_2)

		LD.S		HL,(IY +PD_SPS_save)		;pick up SPS within the new PD into DE

		DEC		HL
		DEC		HL
		DEC		HL
		DEC		HL					;PUSH two entries on the PD's stack

		LD.S		(IY +PD_SPS_save),HL

		LD		DE,AbortCode
		LD.S		(HL),DE

		INC		HL
		INC		HL

	;	DEC	HL						;HL -> new PD +STKPTR
;		LD	(HL),E						;insert the low byte into SPS_save
;		INC	HL
;		LD	(HL),D						;insert the high byte into SPS_save

	.comment	"
		LD		BC,(IY +PD_SPL_save)
		LD.LIL		(PDabort.24),BC
		LD		A,(IY +PD_SPL_save +2)

		LD.LIL		(PDabort.24 +2),A

		LD.LIL		BC,(PDabort.24)

		DEC.L		BC
		LD		A,high AbortCode
		LD.L		(BC),A

		DEC.L		BC
		LD		A,low AbortCode
		LD.L		(BC3

		DEC.L		BC
		LD		A,02
		LD.L		(BC),A					;insert Z80 mem mode code

		LD		(IY +PD_SPL_save),BC			;16bit save

		LD.LIL		A,(PDabort.24 +2)
		LD		(IY +PD_SPL_save +2),A

	"
;	DE has the modified SP value that was just inserted into the PD

		LD		DE,(TerminateParameters.24)
;		EX	DE,HL						;DE = Abortparams, HL -> PD's SPS stack area
;	LD	BC,AbortCode & %FFFF
;		LD	(HL),C
;		INC	HL
;		LD	(HL),B						;insert Abort Process inside the PD's stack area
;	LD	(HL),BC
;	INC	HL
;	INC	HL

		LD		(HL),DE

		EI
		SUB		A,A
		RET


AbortCode:	DI
		LD		C,143					;Terminate Process
		POP		DE
		JP.IL		Xdos.ADL


LDC55:		LD		B,H
		LD		C,L

DeleteProcess:
		LD.S		A,(BC)
		LD		L,A
		INC.S		BC
		LD.S		A,(BC)
		DEC.S		BC
		LD		H,A
		OR		L
		RET.L		Z

		LD		A,L
		CP		E
		JR		NZ,LDC55

		LD		A,H
		CP		D
		JR		NZ,LDC55

		LD.S		A,(HL)
		LD.S		(BC),A
		INC.S		HL
		INC.S		BC
		LD.S		A,(HL)
		LD.S		(BC),A
		SCF
		RET.L


;	Function 158	Attach List

DoAttachList:		DI
			LD.S		(IX+PD_Status),Attach_List
			JP		Dispatcher.ADL


;	Function 159	Detach List

DoDetachList:		DI
			LD.S		(IX+PD_Status),Detach_List
			JP		Dispatcher.ADL


;	Function 160	Set List

DoSetList:		DI
			LD		(DispatchParameters.24),IY
			LD.S		(IX +PD_Status),Set_List
			JP		Dispatcher.ADL


;	Function 161	Conditional Attach List

DoConAttachList:	DI
			LD		A,%F0
			AND.S		A,(IX +PD_List_Console)
			RRCA
			RRCA
			RRCA
			RRCA

			LD		HL,ListAttachTable
			JR		Compare_Attach_entry


;	Function 162	Conditional Attach Console
;	Enter:	IX -> current PD

DoConAttachCon:		DI
			LD		A,%0F
			AND.S		A,(IX +PD_List_Console)		;mask off List bits

			LD		HL,ConAttachTable

Compare_Attach_entry:	ADD		A,A
			LD		E,A
			LD		D,00
			ADD.S		HL,DE

			LD.S		BC,(HL)				;BC = table entry

			EX		DE,HL				;save index into ConAttachTable in DE for later

			LEA		HL,IX +PD_Link			;get a copy of RLR into HL

			SUB		A,A				;clear A and CF
			SBC.S		HL,BC				;now compare RLR to the table entry
			RET.L		Z				;RLR = table entry, was already attached, good exit

			SUB		A,A				;clear A and CF
			SBC		HL,HL				;HL = 0000

			DEC		A				;make A = FF, CF not affected
			SBC.S		HL,BC				;now test for table entry = 0
			RET.L		NZ				;wasn't zero. device belongs to another process

			EX		DE,HL				;HL = pointer to entry in ConAttachTable

			LD.S		(HL),IX				;plug the RLR into the table
			SUB		A,A				;successful exit. PD has been inserted into the available entry
			JP		Dispatcher.ADL


;	Function 163	Get MP/M Version Number

DoGetVersion:		LD		HL,%0121			;H=01 indicating this is MP/M, L=21, indicating the last released BDOS version, rev 2.1
			RET.L


;	Function 164	Get List Number

DoGetListNum:		LD		A,%F0
			AND.S		A,(IX +PD_List_Console)
			RLCA
			RLCA
			RLCA
			RLCA
			RET.L

;	End XDOS.ASM

;	Begin DSPTCH.ASM		DSPTCH is entirely re-written in ADL mode

;		Dispatcher

;	The purpose of Dispatcher is to perform the action required by the status of the current running process, to determine the highest priority ready process, and then to give it to the CPU resource.
;	The procedure takes all the processes linked to the DispReadyList and inserts then inserts them into the Ready List before executing the highest priority ready process.

;	Usually, code elsewhere changes PD_status in the process descriptor and then CALLs the Dispatcher to effect a change to that process, often itself
;	No parameters are passed or returned:	Dispatcher saves all registers and flags upon entry and all registers and flags are restored upon exit

;	DRI originally had a DI and EI instructions at ProcIsRdyToRun:, presumably to reduce interrupt latency. This re-written Dispatcher function runs entirely with interrupts disabled and depends 
;	on running to completion, specifically, to execution of the next Process at which time interrupts are re-enabled. Total elapsed time is a fraction of DRI MP/M II Dispatcher running on 4 mHz Z80
;	Making a subroutine call to the Dispatcher (to here) saves and restores all registers and so is effectivelya null operation to the calling program or process.

;	This section performs a 100% eZ80 machine state save. It uses ADL mode and saves all registers as 24-bit registers
;	Because all Process Descriptors are for now in Common Memory, a full 24-bit pointer to the current active Process Descriptor must be built.
;	This is because 24-bit address of anything in Common changes constantly since Common is logically at the top of the current active 16-bit User or System Bank

;	Dispatcher.ADL is not re-entrant, so do not CALL or JUMP to Dispatcher.ADL from within the Dispatcher or from any of the subroutines it uses


Dispatcher.ADL:		DI
			PUSH		IX
			LD		IX,(ReadyListRoot.24)		;6

			LD		(IX +PD_BC_save),BC		;stash BC

			POP		BC
			LD		(IX +PD_IX_save),BC		;stash IX from BC

			PUSH	AF
			POP		BC
			LD		(IX +PD_AF_save),BC		;stash AF from BC
			LD		(IX +PD_DE_save),DE		;stash DE
			LD		(IX +PD_HL_save),HL		;stash HL
			LD		(IX+ PD_IY_save),IY


;	Interrupt routines already performed the preceding register saves and arrive with 24-bit IX -> PD

	public		DispatchFromInt					;Enter here only from interupt routines. Instead of CALLing, this version requires being jumped to

DispatchFromInt:	CP		A,A				;clear CF
			SBC		HL,HL				;now clear HL
			ADD.S		HL,SP				;ADDing SPS, now HL is a copy of SPS
			LD.S		(IX +PD_SPS_save),HL		;depends on Process Descriptor being MBASE-addressable

			LD.SIS		SP,DispStack & %FFFF		;switch to a local stack for SPS

			SBC		HL,HL				;save SPL and switch to a local 24-bit stack
			ADD		HL,SP
			LD		(IX +PD_SPL_save),HL		;stash SPL
			LD		SP,DispStack_SPL		;switch to a local stack for SPL

			EX		AF,AF'				;next, save the alternate register set ...
			PUSH		AF
			POP		HL
			LD		(IX +PD_AF_prime_save),HL	;stash AF' from HL

			EXX
			LD		(IX +PD_BC_prime_save),BC	;stash BC'
			LD		(IX +PD_DE_prime_save),DE	;stash DE'
			LD		(IX +PD_HL_prime_save),HL	;stash HL'

			LD		A,%FF
			LD		(InDispatcher.24),A		;set the InDispatcher.24 flag to TRUE

			LD		A,(IX +PD_Status)
			OR		A,A
			JP		Z,ProcIsRdyToRun		;PD status says process is ready to run


;	The current Process Status is not ready for CPU,so leave the current PD in IX and BC and set the next link as the new ReadyListRoot
;	This means we next vector to a routine based on the status of the current PD pointed to by IX, not what's in ReadyListRoot

;	... and the operation performed by the next two instructions effectivelly removes the cuurent active PD from the Ready list since its PD.status was other thany "Ready"

$$:			LD		HL,(IX +PD_Link)		;pick up the link to the next PD and make it the current RLR
			LD.SIS		(ReadyListRoot & %FFFF),HL	;this effectively removes the current PD from the ready list

			LEA		BC,IX +PD_Link			;copy RLR value at time of entry of Dispatcher to BC
			LD		IY,(DispatchParameters.24)	;IY = passed parameters meant for Dispatcher

			SBC		HL,HL				;2
			EX		DE,HL				;1 DE = 000000
			LD		HL,PDstatSvcTbl.24		;4

			LD		E,A				;1 use the value of the PD_Status as an index
			ADD		HL,DE				;1 vectors are 3 byte entries
			ADD		HL,DE				;1
			ADD		HL,DE				;1   11

			LEA		DE,IY +0			;IY and DE = passed parameters, IX and BC = RLR
			LD		HL,(HL)
			JP		(HL)				;execute per the PD status entry: IX = DispPDadr, but NOT the just updated ReadyListRoot


PDstatSvcTbl.24:	dw24		ProcIsRdyToRun			; 0 = process is ready to run
			dw24		ProcIsQing			; 1 = process is dequeueing
			dw24		ProcIsQing			; 2 = process is enqueueing
			dw24		ProcIsRdyToRun			; 3 = process is polling, polling no longer supported
			dw24		ProcWaitng4Flg			; 4 = process is waiting for a flag
			dw24		ProcIsOnDelay			; 5 = process is on the delay list
			dw24		DispatchSetList			; 6 = never was implemented in MP/M II
			dw24		ProcTerminate			; 7 = terminate process
			dw24		DispatchSetPriority		; 8 = set process priority
			dw24		Dispatch_Process		; 9 = dispatch
			dw24		DispatchAttachConsole		;10 = attach console
			dw24		DispatchDetachConsole		;11 = detach console
			dw24		DispatchSetConsole		;12 = set console
			dw24		DispatchAttachList		;13 = attach list
			dw24		DispatchDetachList		;14 = detach list


	if	NewFlagLogic

ProcWaitng4Flg:		LD		HL,SystemFlagTable
			ADD		HL,DE
			ADD		HL,DE				;Upper bytes have been cleared so that 24-bit arithmetic works from here on
			ADD		HL,DE
			ADD		HL,DE				;each table entry is 4 bytes, one 24-bit word plus one status byte

	if	UsePD_Flags

			RES		7,(IX _PD_Flags)		;set the End Of Linked List indicator in this PD {this may not actually be needed}
	else

			LD		(HL),IX				;write the address of the current PD into SystemFlags table
			SBC		HL,HL				;Carry Flag is already cleared here, make HL = 0000
			LD.S		(IX +PD_Link),HL		;set PD_Link to 0000
	endif		



	else

ProcWaitng4Flg:		LD		HL,SystemFlags
			ADD.S		HL,DE
			ADD		HL,DE				;Upper bytes have been cleared so that 24-bit arithmetic works from here on
			LD.S		(HL),IX				;write the address of the current PD into SystemFlags table

			SBC		HL,HL				;Carry Flag is already cleared here, make HL = 0000
			LD.S		(IX +PD_Link),HL		;set PD_Link to 0000

	endif
			JP		ProcIsRdyToRun


ProcIsOnDelay:		CALL		DelayListInsert			;requires IX -> PD

			JP		ProcIsRdyToRun


ProcTerminate:		LD		A,(IX +PD_MemSeg)
			INC		A
			JR		Z,$F

			LD		A,%FF

$$:			RRA
			JR		C,LDE13				;bit 0 is set

			INC		E
			JR		Z,LDE34				;do not release memory allocated. terminate immediately

			JR		LDE73				;Process is unabortable?


;	release bank only if BDOS system reset was CALLed

LDE13:			LD		HL,(DispatchParameters.24)
			INC		H
			JR		Z,LDE34

			LD		A,(IX +PD_MemSeg)
			OR		A,A
			JR		Z,LDE34				;never release OS memory segment

		;	LD		HL,MemSegTable
		;	ADD		A,A
		;	ADD		A,A
		;	LD		E,A
		;	LD		D,00
		;	ADD.S		HL,DE
		;	LD		B,H
		;	LD		C,L

			ADD		A,A
			ADD		A,A				;multiply by 4, the size of a table element
			LD		E,A
			LD		D,00

			LD		IY,MemSegTable
			ADD.S		IY,DE

			CALL.IL		DoMemoryFree

LDE34:			LEA		BC,IX +PD_Link
			CALL		RlsConsole			;release the console associated with this PD

			LEA		BC,IX +PD_Link
			CALL		RlsList				;release the printer

	.comment 	"
			LEA		BC,IX +PD_Link
			LD		HL,ThreadRoot			;HL -> the bginning of the ThreadRoot linked list of PDs regardless of status


;	Remove this PD from the list of PDs within the Thread linked list of PDs

;	Enter:	HL -> ThreadRoot	BC -> current PD
;	PD.Thread always has the base address of a PD

LDE4B:		
			LD.S		DE,(HL)				;HL = Thread element DE = (ThreadRoot) or Thread element (next)
			LD		A,E
			CP		A,C				;compare low bytes of PD_Links
			JR		NZ,LDE58			;no match

			LD		A,D
			CP		A,B				;compare high bytes of PD_Links
			JR		Z,LDE5F				;match


;	match found -the current PD matches this one in the Thread linked list of PDs

LDE58:			LD		HL,PD_Thread
			ADD		HL,DE				;index into PD_Thread of the PD with Thread linked list of PDs
			JR		LDE4B

LDE5F:									;HL = PD adress of prior Thread element, DE = PD adress of next element in Thread linked list
			EX		DE,HL				;DE = PD adress of prior Thread element, HL = PD adress of next element in Thread linked list

			PUSH		HL				;HL = PD adress of next element in Thread linked list, a copy saved on the stack

			LD		BC,PD_Thread			;HL = PD adress of next element in Thread linked list
			ADD.S		HL,BC				;index into PD.Thread

									;DE = PD adress of prior Thread element
			LD.S		HL,(HL)				;HL = next, next Thread element (PD_Thread)
			EX		DE,HL				;DE = next, next Thread element (PD_Thread)  HL = PD adress of prior Thread element
			LD.S		(HL),DE				;write PD address of prior Thread into next, next Thread element (PD_Thread)

			POP		BC
	"

;	Remove this PD from the list of PDs within the Thread linked list of PDs

;	Enter:	IX -> current PD;	PD.Thread contents has the next PD.adr (not the address of the next PD.Thread)

			LD		IY,ThreadRoot			;start at the beginning of the Thread linked list
			LEA		BC,IX +PD_Link			;put a copy of the current PD in BC for comparison testing

$$:			LEA		DE,IY +0			;save a copy of the prior Thread link in DE, PD.Thread
			LD.S		IY,(IY +0)			;advance to the next PD address, PD.adr, of the Thread linked list

			LEA		HL,IY +0			;HL = [prospective] PD address of prior
			CP		A,A				;clear Carry Flag
			SBC.S		HL,BC
			JR		Z,$F				;this element of Thread matches the current PD

			LEA		IY,IY +PD_Thread		;no match yet ...prepare for the next match test by changing IY from PD_Link to point to PD.Thread
			JR		$B

$$:
			LD.S		IY,(IY +PD_Thread)		;read in matched PD's (PD.Thread) IY = PD.adr
			EX		DE,HL				;move the saved copy of the prior Thread element from DE to HL
			LD.S		(HL),IY				;write PD.adr, prior element into PD thread next, next, effectively removing the current PD from the Thread linked list
									;BC -> current PD for next operation

	external	RemoveFiles.Z80					;in RESBDOS

			CALL.IS		RemoveFiles.Z80 & %FFFF

			JP		ProcIsRdyToRun

LDE73:
			LD.S		(IX +PD_Status),Ready_To_Run
			JR		LDE82


DispatchSetPriority:	LD		E,IYL				;passed parameters are in IY
			LD		(IX +PD_Priority),E

LDE82:
			LD.SIS		HL,(DispReadyList & %FFFF)	;make this
			LD.S		(IX +PD_Link),HL
			LD.SIS		(DispReadyList & %FFFF),IX	;put the active PD into the Dispatcher Ready List
			JP		ProcIsRdyToRun

DispatchDetachConsole:
			CALL.IL		DetachConsole
			JR		LDE82

DispatchSetConsole:
			CALL.IL		DetachConsole

			LD		A,NumOfConsoles			;passed parameter is in IYL		
			CP		A,IYL
			JR		C,ProcIsRdyToRun		;bad Console #

			LD		A,%F0
			AND.S		A,(IX +PD_List_Console)		;new: setting Console should leave List alone, right?
			OR		A,IYL				;passed parameter is in IYL
			LD.S		(IX +PD_List_Console),A
DispatchAttachConsole:
			CALL.IL		AttachConsole

			JR		ProcIsRdyToRun

DispatchAttachList:
			CALL.IL		AttachList

			JR		ProcIsRdyToRun

DispatchDetachList:
			CALL.IL		DetachList

			JR		LDE82

DispatchSetList:
			CALL.IL		DetachList

			LD		A,IYL
			ADD		A,A
			ADD		A,A
			ADD		A,A
			ADD		A,A
			LD		B,A

			LD		A,%0F
			AND.S		A,(IX +PD_List_Console)
			OR		A,B
			LD.S		(IX +PD_List_Console),A
			CALL.IL		AttachList

			JR		LDE82


ProcIsQing:		LEA		IX,IY +0			;3	first step in swapping IX and IY
			LD		IYL,C				;2	IX = params
			LD		IYH,B				;2	IY = current PD
			JR		$F


;	a status of Dispatch means this PD needs to be inserted into the Ready link list based on Status priority

Dispatch_Process:	LEA		IY,IX+0				;copy the IX pointer to IY
			LD		IX,ReadyListRoot		;start at the beginning of the list of running processes (this currently running process)
$$:
			CALL.IL		Insert_PD_by_priority


;	Inspect processes placed in the dispatcher-ready List and place any readied devices on the Ready List (list of running processes)


	if	UsePD_Flags

ProcIsRdyToRun:
			LD		IY,(DispReadyList)
			BIT		7,(IX +PD_Flags)
			JR		Z,StartupNextProcess		;exit only when the PD is at the end of the DispReady list	
	;insert more code here ...

	else

ProcIsRdyToRun:
			LD.SIS		IY,(DispReadyList & %FFFF)
			LD		A,IYL
			OR		A,IYH
			JR		Z,StartupNextProcess		;exit only when the PD is at the end of the DispReady list
	endif
			LD.S		DE,(IY +PD_Link)		;read forward in the linked list before IY changes ...
			LD.SIS		(DispReadyList & %FFFF),DE

			LD.S		(IY +PD_Status),Ready_To_Run	;declare the Process as qualified for the CPU resource

			LD		IX,ReadyListRoot
			CALL.IL		Insert_PD_by_priority		;insert this 'readied' Process into the RLR list

			JR		ProcIsRdyToRun			;keep looping


StartupNextProcess:
			LD.SIS		IX,(ReadyListRoot & %FFFF)	;set IX -> to the *next* Process in the Ready List {ReadyListRoot.24 has the prior process: ... will be updated}
			LD.S		A,(IX +PD_MemSeg)		;look up the Bank #

			CP		A,%FF				;check if  A = F, if so,check Process is either resident in Common or ADL and Bank doesn't change
			JR		NZ,ChangeBank			;Process MemSeg indicates no need to bank switch

			LD		A,MB
			JR		$F				;skip changing the bank	


ChangeBank:		OR		A,SystemRAMbase
			LD		MB,A				;2T	change MBASE to the new bank, but only if in ADL mode
			OUT0		(RAM_ADDR_U),A			;4T	MP/M Common bank is moved on top of new MBASE

$$:			LD		H,A				;1 put the new bank in H
			SUB		A,A
			LD		(InDispatcher.24),A		;reset the InDispatcher.24 flag
			LD		L,A				;1 L = 0

			ADD		HL,HL				;1
			ADD		HL,HL				;1
			ADD		HL,HL				;1
			ADD		HL,HL				;1

			ADD		HL,HL				;1
			ADD		HL,HL				;1
			ADD		HL,HL				;1
			ADD		HL,HL				;1 shift HL 8 bits to the left

			EX		DE,HL				;1 move to DE
			ADD		IX,DE				;2 add to merge the bank number to the 16 bit PD.adr
			LD		(ReadyListRoot.24),IX		;6	19


	if	ValidNextProcessCheck					;check next process address for validity

			LD		IY,(IX +PD_SPL_save)		;point IY to what will be the new SPL address
			LD		A,(IY +0)			;this is the ADL mode byte on the stack

			CP		A,03
			JR		Z,NextProcessIsADL

			CP		A,02
			JR		Z,ModeCodeIsGood		;no other way to check for valid Z80 mode address
			JR		$				;mode byte is invalid

NextProcessIsADL:	LD		DE,(IY +1)			;bump one location past the ADL mode byte
			LD		HL,%C00000			;the lowest vaild exectable location
			CP		A,A
			SBC		HL,DE
			JR		NC,$				;executable location is below C00000

			LD		HL,%C7FFFF			;the highest executable location
			CP		A,A
			SBC		HL,DE
			JR		C,$				;next executable location is above C7FFFF
ModeCodeIsGood:
	endif

;	restore machine state for the next Process about to get the CPU resource ....

			LD		HL,(IX+PD_AF_prime_save)
			PUSH		HL
			POP		AF				;restore AF'
			EX		AF,AF'				;switch AF' to the background

			LD		BC,(IX +PD_BC_prime_save)	;restore BC'
			LD		DE,(IX +PD_DE_prime_save)	;restore DE'
			LD		HL,(IX +PD_HL_prime_save)	;restore HL'
			EXX						;switch these 3 registers to the background

			LD		HL,(IX +PD_AF_save)
			PUSH		HL
			POP		AF				;restore AF

			LD		HL,(IX +PD_SPS_save)
			LD.S		SP,HL				;restore SPS

			LD		HL,(IX +PD_SPL_save)
			LD		SP,HL				;restore SPL

			LD		BC,(IX +PD_BC_save)		;restore BC
			LD		DE,(IX +PD_DE_save)		;restore DE
			LD		HL,(IX +PD_HL_save)		;restore HL
			LD		IY,(IX +PD_IY_save)		;restore IY
			LD		IX,(IX +PD_IX_save)		;restore IX

			EI
			RET.L						;SPL -> return CPU mode. The next Process's next instruction might be at (SPL) or might be at (SPS)


;	Insert Process Descriptor (into a linked list PDs)

;	inserts processes into Ready, Delay and Queue lists, in PD_Priority order

;	The purpose of Insert_PD_by_priority is to place a PD into a linked list pointed to by the passed parameter in priority order. The algorythm searches
;	for a process in the list with a lower priority to make the insertion. This ensures that processes of the same priority are round-robin scheduled.

;	specific function: inserts the PD pointed to by IY into the list pointed to by IX

;	Enter:	IX -> list root (whose contents contains the location of the first elementof a linked list of PDs)   IY -> PD to evaluate for insertion into this list of PDs
;	register usage:	IX,IY,HL,DE,BC

Insert_PD_by_priority:	LEA		DE,IX +0			;save a copy of the root address IX in DE before we move to the next link
			LD.S		IX,(IX +PD_Link)		;go to the next link
                        		
			CP		A,A
			SBC		HL,HL				;zero out 24-bit HL

			LEA		BC,IX +0			;make a copy of IX in BC so that IX can be tested for an end-of-list marker
			SBC		HL,BC
			JR		Z,EndOfList			;0000 means end of this specific linked list of PDs

			LD.S		A,(IY +PD_Priority)		;get PD_Priorty from the new PD
			CP.SIL		A,(IX +PD_Priority)		;compare to the this existing PD within this list			
			JR		NC,Insert_PD_by_priority	;if new PD status is equal or higher than the one in RLR,try the next PD
EndOfList:
			LD.S		(IY +PD_Link),IX		;insert the address of the first found PD with a lower priority into the new PD

			EX		DE,HL
			LD.S		(HL),IY				;insert the address of this list's stored root. PD found that has alower priority gets linked to the new PD
			RET.L



;EndOfList:		RES		7,(IY +PD_Flags)		;this PD is no longer at the end of the linked list	

;			SET		7,(IX +PD_Flags)		;this PD is now at the end of the linked list
;			EX		DE,HL
;			LD.S		(HL),IY				;insert the address of this list's stored root. PD found that has alower priority gets linked to the new PD
;			RET.L





;	Delay List Insert	-CALLed only by Dispatcher

;	The purpose of the DelayListInsert procedure is to place a PD on the delay list. The Dispatcher just removed this process from the Ready (for CPU) list.The Delay List is maintained in
;	 such a manner that the tick counts in the process descriptor represent the value required to produce the requested delay, by adding together all the tick counts of the proceeding
;	 processes on the Delay List

;	Enter:	IY = # ticks (Function 141 entry in DE)	IX -> PD to insert into the Delay List
;	Exit:	none

;	Register Usage:	IX -> PD of currently active PD, now being inserted into the Delay list; it was just micoseconds ago removed from the Ready list
;			IY -> PDs in the Delay List
;			BC -> copy of PD being looked at within the Delay List
;			DE = "Accum", the working Delay difference value


DelayListInsert:	INC		IY
			LD.S		(IX +PD_Delay_Parameter),IY	;use this as temp storage
			LD		IY,DelayListRoot

			SUB		A,A
			INC		A
			LD		(DelayClockState.24),A		;in case XIOS Flag 1, the clock, isn't already active ...

			SBC		HL,HL				;to init Accum in DE to 0000




$$:			EX		DE,HL				;move current running Accumulator from HL to DE
		;	LEA		BC,IY +PD_Link			;preserve a copy of the pointer to this PD in the Delay List in BC

			LD		(PriorDelayPD),IY

			LD.S		IY,(IY +PD_Link)		;advance to the next PD in the Delay linked list
	;		LD		A,IYL
	;		OR		A,IYH
			LEA		BC,IY+0
			CP		A,A
			SBC		HL,HL
			SBC		HL,BC
			JR		Z,$F				;PD.Link = 0000, end of Delay List

			LD.S		HL,(IY +PD_Delay_Parameter)
			ADD		HL,DE				;add Accum + the Delay_Parameter at this PD

			LD.S		A,(IX +PD_Delay_Parameter)
			SUB		A,L
			LD.S		A,(IX +PD_Delay_Parameter +1)
			SBC		A,H				;DispatchParameters - (Accum + the Delay_Parameter)
			JR		NC,$B				;subtraction result not needed

;	push	hl

;	push	hl
;	pop	bc

;	LD.S		HL,(IX +PD_Delay_Parameter)
;	cp	a,a
;	SBC	HL,BC
;	pop	hl
;	JR		NC,$B				;subtraction result not needed


$$:
			LD.S		(IX +PD_Link),IY		;insert the PD.PD_Link into our own PD

	;		LD		L,C
	;		LD		H,B				;copy prior PD into HL

			LD		HL,(PriorDelayPD)
			LD.S		(HL),IX				;insert this next PD into the prior PD

			LD.S		HL,(IX +PD_Delay_Parameter)	;pick up passed Delay parameter
			CP		A,A
			SBC		HL,DE				;subtract passed Delay parameter - Accum

			LD.S		(IX +PD_Delay_Parameter),HL	;insert Accum into this PD

			LD.S		DE,(IX +PD_Link)	
			LD		A,E
			OR		A,D
			RET		Z				;end of Delay linked list

			EX		DE,HL				;put Accum in DE
			LD.S		HL,(IY +PD_Delay_Parameter)	;read in this PD's Delay
			SBC		HL,DE				;subtract Delay_Parameter - Accum, previous OR  A,A cleared CF
			LD.S		(IY +PD_Delay_Parameter),HL	;insert results into this PD
			RET


PriorDelayPD:		ds		3

;			End DSPTCH.ASM
;			Begin QUEUE.ASM

;	Function 134	Make Queue

;	The purpose of the MakeQueue procedure is setup a Queue Control Block. A queue is configured as either "circular" or "linked" depending on themessage size.
;	Message sizes 0, 1 or 2 are Circular Queues, while message sizes of 3 or more are Linked Queues. Note that this MakeQueue does not also include opening the
;	queue. A CALL to the system function OpenQueue is required to do that.

;	Enter:	IY -> address of QCB	

DoMakeQueue:		LD		HL,2
			LD.S		BC,(IY +QCB.Message_Length)
			CP		A,A
			SBC		HL,BC
			JR		C,Setup_Linked_Queue		;Message Length is 3 or more, this is a linked queue

			LD		L,H
			EX		DE,HL				;DE=0000

			LD.S		(IY +QCB.Message_In),DE		;setup this circular queue
			LD.S		(IY +QCB.Message_Out),DE
			LD.S		(IY +QCB.Message_Count),DE
			JR		DoMakeQueueExit


Setup_Linked_Queue:	CP		A,A				;setup this linked queue
			SBC		HL,HL
			LD.S		(IY +QCB.Message_Head),HL	;set QCB.Message_Head = 0000

			LEA		HL,IY +QCB.Message_Head		;HL -> Buffer
			LD.S		(IY +QCB.Message_Tail),HL	;set  QCB.Message_Tail = -> QCB.Message_Head

			LEA		HL,IY +QCB.Buffer
			LD.S		(IY +QCB.Buffer_Head),HL	;set QCB.Buffer_Head = -> QCB.Buffer

			LD.S		BC,(IY +QCB.Message_Length)
			INC		BC
			INC		BC				;BC = (message length) +2

			LD.S		DE,(IY +QCB.Nmb_Msgs)		;DE = (QCB.Num_msgs)

$$:			DEC		DE				;DE = (QCB.Num_msgs), decrement number of messages by 1
			LD		A,D
			OR		A,E
			JR		Z,NoMoreMessages

			ADD.S		HL,BC				;HL -> Buffer +Message_len ... advance pointer into Buffer by 2 bytes
			LD.S		(IY +QCB.Buffer),HL		;insert -> Buffer into Buffer offset (by message length)
			JR		$B

NoMoreMessages:
			LD.S		(HL),DE				;zero out location calculated inside QCB.Buffer
			LD.S		(IY +QCB.Buffer),HL		;store that pointer at the base QCB.Buffer

DoMakeQueueExit:
			LD.S		(IY +QCB.DQPH),DE		;(QCB.DQPH) = 0000
			LD.S		(IY +QCB.NQPH),DE		;(QCB.NQPH) = 0000
			DI
			LD.SIS		HL,(QueueListRoot & %FFFF)
			LD.S		(IY +QCB.Queue_Link),HL

			LD.SIS		(QueueListRoot & %FFFF),IY
			CALL.IL		ExitRegion

			JP		Dispatcher.ADL


;	Function 135	Open Queue

;	OpenQueue is CALLed with a pointer to a User Queue Control Block. It then compares the ASCII name string in that block with the ASCII name strings in all
;	linked queues starting with QueueListRoot. When a match is found, this function inserts the address of the matching queue into the CALLer's User Queue Control Block

;	Enter:		IY -> address of User Queue Control Block

;	register usage:	IX ->	queue linked list			DE	copy of IX: consumed in comparing name strings		
;			IY ->	the UQCB passed to this function call	HL	copy of IY: consumed in comparing name strings

DoOpenQueue:		DI
			LD		IX,QueueListRoot		;point to beginning of the linked list of queues (alll are QCBs)
CheckNextQueue:
			LD.S		IX,(IX +UQCB.Pointer)		;advance to the next queue in the linked list of queues
			LD		A,IXL
			OR		A,IXH				;check for end-of-queue marker ... 0000
			JR		Z,EndOfQueueList		;no more queues in the queue list to compare to

			LEA		HL,IX +QCB.Name_0		;set HL pointing to the first character of the name in this queue form the linked list of queues
			LEA		DE,IY +UQCB.Name		;set DE pointing to the first character of the name in the User Queue Control Block
			LD		B,8				;set B to count of 8. There are 8 characters in a name string
CompareNextCharacter:
			LD.S		A,(DE)				;3
			CP.S		A,(HL)				;3
			JR		NZ,CheckNextQueue		;this element within the two name strings don't match, so try the next queue in the linked list of queues

			INC		DE				;1
			INC		HL				;1
			DJNZ		CompareNextCharacter		;4 loop back to look for a match with the next character

			LD.S		(IY +UQCB.Pointer),IX		;fall through to here if all 8 bytes in the two queue name fileds match
			LD		A,%FF				;success exit

EndOfQueueList:		EI
			CPL						;set XDOS return code
			RET.L


;	Function 136	Delete Queue
;	Enter:	IY -> Queue Control Block

DoDeleteQueue:		CP		A,A
			SBC		HL,HL
			EX		DE,HL

			DI
			LD.S		HL,(IY +QCB.DQPH)
			SBC		HL,DE
			JR		NZ,DeleteQueueFailExit		;queue is dequeueing, reject

			LD.S		DE,(IY +QCB.NQPH)
			CP		A,A
			SBC		HL,DE
			JR		NZ,DeleteQueueFailExit		;queue is enqueueing, reject		

			LD.S		BC,(IY +QCB.Queue_Link)		;BC has the contents of what the submitted QCB points to
			LD		IX,QueueListRoot		;start at the beginning of the queue linked list

$$:			LD		A,IXL
			OR		A,IXH
			JR		Z,DeleteQueueFailExit		;found end-of-queue marker

			LEA		HL,IY +QCB.Queue_Link		;make a copy of submitted queue address in HL
			CP		A,A
			SBC		HL,BC				;compare it with the one inside ->(IX)
			JR		Z,$F

			LD.S		IX,(IX +QCB.Queue_Link)		;read in the next link
			JR		$B

$$:
			LD.S		(IX +QCB.Queue_Link),BC
			CALL.IL		ExitRegion

			SUB		A,A				;set Success XDOS return code
			JP		Dispatcher.ADL			;return to the entity that made a System CALL to XDOS

DeleteQueueFailExit:
			CALL.IL		ExitRegion

			LD		A,%FF				;set Failure XDOS return code
			JP		Dispatcher.ADL


;	Function 137	Read Queue

;	The purpose of Read Queue is read a message from the specified queue. If no message is available, the calling
;	process is placed into the DQ status, relinquishing the CPU, until a message is posted to (written to) the queue.

;	The routine reads a message from a queue. If no message is availale, the calling process status is 
;	chenaged to "dequeueing" is suspended from the CPU resource until a message is posted (written to) the same queue.

;	Enter:	IY -> User Queue Control Block

DoReadQueue:
			LD.S		IX,(IY +UQCB.Pointer)		;IX  = (UQCB.pointer)  =  -> QCB

			LD		HL,2
			LD.S		DE,(IX +QCB.Message_Length)	;look at (Message Length) of submitted QCB
			CP		A,A
			SBC		HL,DE
			JR		C,ReadLinkedQueue		;Message Length is 3 or more


;	Message Length is 2 or less, so this means we're reading a message from a circular queue

			DI
			LD.S		BC,(IX +QCB.Message_Count)
			LD		A,C
			OR		A,B
			JP		Z,ExitReadQueue			;message count is 0

			LD		A,E
			OR		A,A
			JR		Z,Check_if_MX_queue		;message length is 0

			LD.S		BC,(IX +QCB.Message_Out)	;BC = (QCB.Message_Out)
			LEA		HL,IX +QCB.Buffer		;HL = -> QCB.buffer
			ADD.S		HL,BC				;HL = (QCB.Message_Out) + QCB.Buffer
			LD.S		DE,(IY +UQCB.Message_Pointer)

			DEC		A
			JR		Z,$F				;skip the next operation since Message Length = 1

			ADD.S		HL,BC				;HL = QCB.Buffer + (MessageOut) x2 (inside message buffer)
			LDI.S
$$:
			LDI.S

			LD.S		HL,(IX +QCB.Nmb_Msgs)
			LD.S		BC,(IX +QCB.Message_Out)
			INC		BC
			CP		A,A
			SBC		HL,BC
			JR		NZ,StoreMessageOut		;doesn't match

			LD		BC,0000				;count = # of messages, so set messages out to 0000
StoreMessageOut:
			LD.S		(IX +QCB.Message_Out),BC
			JR		DecrMessageCount


Check_if_MX_queue:	LD		HL,%584D			;%584D = 'MX' (assembler won't accept HL,'MX')
			LD.S		BC,(IX +QCB.Name_0)		;and CF is always already cleared
			SBC		HL,BC				;test if first two characters in name = "MX"
			JR		NZ,DecrMessageCount


;	This is a Mutually Exclusive queue.   MXqueues store the PD address of the queue reader in its message buffer

			LD.SIS		HL,(ReadyListRoot & %FFFF)
			LD.S		(IX +QCB.Buffer),HL		;insert current PD here
DecrMessageCount:
			LD.S		BC,(IX +QCB.Message_Count)
			DEC.S		BC
			LD.S		(IX +QCB.Message_Count),BC
			JR		Ready_NQPH


;	verified that this queue is a Linked Queue

ReadLinkedQueue:	DI
			LD.S		HL,(IX +QCB.Message_Head)	;HL = (QCB.Message_Head) = LQCB.message link
			LD		A,L
			OR		A,H
			JR		Z,ExitReadQueue			;LQCB.message link = 0000

			LD.S		DE,(HL)				;DE = LQCB.message link
			LD.S		(IX +QCB.Message_Head),DE	;LQCB.message head = LQCB.message link

			LD		A,E
			OR		A,D
			JR		NZ,$F				;if message link = 0, then LQCB.message tail = LQCB.message head

			LEA.S		BC,IX +QCB.Message_Head
			LD.S		(IX +QCB.Message_Tail),BC	;since LQCB.message link =0, make LQCB.message tail -> LQCB.message head
$$:
			CALL.IL		ExitRegion

			DI
			LD.S		DE,(IX +QCB.Buffer_Head)
			LD.S		(HL),DE
			LD.S		(IX +QCB.Buffer_Head),HL

			INC.S		HL
			INC.S		HL				;HL = source LQCB.message link +2
			LD.S		DE,(IY +UQCB.Message_Pointer)	;DE = destination
			LD.S		BC,(IX +QCB.Message_Length)	;BC = byte count
			LDIR.S
Ready_NQPH:
			LD.S		IY,(IX +QCB.NQPH)		;IY = (QCB.NQPH) ..the PD address
			LD		A,IYL
			OR		A,IYH
			JP		Z,ExitRegion			;actually, no PD here ...so just re-enable interrupts and exit

			LD.S		(IY +PD_Status),Ready_To_Run		
			LD.S		DE,(IY +PD_Link)		;get the address of the next PD in the DQ list
			LD.S		(IX +QCB.NQPH),DE		;insert it in this queue

			LD		IX,DispReadyList
			CALL.IL		Insert_PD_by_priority		;insert this PD into the Dispatcher Ready list. XY,IY are setup


;	test for XIOS exit region jump: various XDOS procedures exits here so that various XDOS functions won't enable interrupts

	public		ExitRegion

ExitRegion:		LD		A,(InDispatcher.24)
			OR		A,A
			RET.L		NZ

			EI
			RET.L


;	there was no message in the queue to read, so this Process will be suspended from the CPU resource until another Process writes a message to this queue

ExitReadQueue:
			LEA.S		HL,IX +QCB.DQPH
			LD		(DispatchParameters.24),HL

			LD.SIS		IX,(ReadyListRoot & %FFFF)
			LD.S		(IX +PD_Status),DeQueueing

			CALL.IL		Dispatcher.ADL			;enter Dispatcher to suspend this process status

			JP		DoReadQueue

Ready_DQPH:
			LD.S		IY,(IX +QCB.DQPH)
			LD		A,IYL
			OR		A,IYH
			JP		Z,ExitRegion			;link is 0000 so enable interrupts and exit

			LD.S		(IY +PD_Status),Ready_To_Run
			LD.S		DE,(IY +PD_Link)
			LD.S		(IX +QCB.DQPH),DE

			LD		IX,DispReadyList
			CALL.IL		Insert_PD_by_priority

			JR		ExitRegion			;has a RET.L


;	Function 138	Conditional Read Queue

;	Enter:	IY -> UQCB

DoConReadQueue:
			LD.S		IX,(IY +UQCB.Pointer)		;IX  = (UQCB.pointer)  =  -> QCB

			LD		HL,2
			LD.S		DE,(IX +QCB.Message_Length)	;look at the high byte of Message Length
			CP		A,A
			SBC		HL,DE
			JR		C,LE1E4				;Message Length is 3 or more

			DI						;message length is 0, 1 or 2
			LD.S		HL,(IX +QCB.Message_Count)
			JR		LE1E8				;get the message count into HL and

LE1E4:			DI
			LD.S		HL,(IX +QCB.Message_In)

LE1E8:			LD		A,H
			OR		A,L
			CPL						;set failure XDOS return code if A was 00
			JP		Z,Dispatcher.ADL		;return to the entity that made a System CALL to XDOS

			CALL.IL		DoReadQueue			;IY is already pointing to UQCB

			SUB		A,A				;set success XDOS return code
			RET.L						;return to the entity that made a System CALL to XDOS


;	Function 139	Write Queue

;	Enter:		IY? now, was BC = Passed paramter:  -> User Queue Control Block

;	Register usage:	IX -> QCB	 derived from (IY +UQCB.pointer)		IY -> UQCB

DoWriteQueue:
			LD.S		IX,(IY +UQCB.Pointer)		;IX  = (UQCB.pointer)  =  -> QCB

			LD		HL,2
			LD.S		DE,(IX +QCB.Message_Length)	;look at the high byte of Message Length
			CP		A,A
			SBC		HL,DE
			JR		C,WriteLinkedQueue		;Message Length is 3 or more

			DI
			LD.S		HL,(IX +QCB.Message_Count)	;BC = (QCB.Message_Count)
			LD.S		DE,(IX +QCB.Nmb_Msgs)
			CP		A,A
			SBC		HL,DE
			JP		Z,WriteQueue_NoMessage		;QCB.Message_Count   =   QCB.Nmb_Msgs
;LE22B:
			LD.S		A,(IX +QCB.Message_Length)	;QCB.Message_Count   is NOT =    QCB.Nmb_Msgs
			OR		A,A				;now check for QCB.Message_Length = 0000
			JR		Z,LE274				;QCB.Message_Length = 0000

			LEA		HL,IX +QCB.Buffer
			LD.S		DE,(IX +QCB.Message_In)
			ADD.S		HL,DE				;index into Buffer where current message is

			CP		A,01
			JR		Z,$F

			ADD.S		HL,DE				;QCB.Message_Length is = 2

$$:			EX		DE,HL
			LEA		HL,IY +UQCB.Message_Pointer
			LD		B,00
			LD		C,A
			LDIR.S						;copy 1 or 2 bytes

			LD.S		BC,(IX +QCB.Message_In)
			INC		BC				;BC = (QCB.Nmb_Msgs) +1

			LD.S		HL,(IX +QCB.Nmb_Msgs)
			CP		A,A
			SBC		HL,BC				;compare (QCB.Message_In) +1 = (IY +QCB.Nmb_Msgs)
			JR		NZ,$F

			LD		BC,0000				;fall through here if  (QCB.Nmb_Msgs) = (IY +QCB.Message_In)
$$:
			LD.S		(IX +QCB.Message_In),BC		;store new  value for QCB.Message_In at QCB.Message_In a
LE274:
			LD.S		BC,(IX +QCB.Message_Count)
			INC		BC
			LD.S		(IX +QCB.Message_Count),BC	;increment QCB.Message_Count

			CALL.IL		Ready_DQPH				

			JP		Dispatcher.ADL			;return to the entity that made a System CALL to XDOS
			

WriteLinkedQueue:	DI						;we're writing a message to linked queue
			LD.S		HL,(IX +QCB.Buffer_Head)	;read in contents of (QCB.Buffer_Head) and test for  = 0000
			LD		A,L
			OR		A,H
			JR		Z,WriteQueue_NoMessage		;(QCB.Buffer_Head) = 0000

			LD.S		BC,(IX +QCB.Message_Length)
			LD.S		HL,(IY +UQCB.Message_Pointer)
			LD.S		DE,(IX +QCB.Buffer_Head)
			INC		DE
			INC		DE
			LDIR.S

			CP		A,A
			SBC		HL,HL
			EX		DE,HL

			LD.S		HL,(IX +QCB.Buffer_Head)
			LD.S		(HL),DE				;zero out QCB.Buffer_Head
			EX		DE,HL

			LD.S		HL,(IX +QCB.Message_Tail)
			LD.S		(HL),DE

			LD.S		DE,(HL)				;read in using pointer that was at (QCB.Buffer_Head) and write it to (QCB.Buffer_Head)
			LD.S		(IX +QCB.Buffer_Head),DE

			CALL.IL		Ready_DQPH

			JP		Dispatcher.ADL			;return to the entity that made a System CALL to XDOS


WriteQueue_NoMessage:	LEA		HL,IX +QCB.NQPH
			LD		(DispatchParameters.24),HL

			LD.SIS		IX,(ReadyListRoot & %FFFF)
			LD.S		(IX +PD_Status),EnQueueing

			CALL.IL		Dispatcher.ADL

			JP		DoWriteQueue			;loop back again


;	Function 140	Conditional Write Queue

DoConWriteQueue:	DI
			LD.S		IX,(IY +UQCB.Pointer)		;IX  = (UQCB.pointer)  =  -> QCB

			LD		HL,2
			LD.S		DE,(IX +QCB.Message_Length)	;look at the high byte of Message Length
			SUB		A,A
			SBC		HL,DE
			JR		C,LE311				;Message Length is 3 or more

			LD.S		HL,(IX +QCB.Nmb_Msgs)
			LD.S		HL,(HL)				;HL = (QCB.Message_Length)
			JR		LE315


LE311:			CCF
			SBC		HL,HL
LE315:
			LD.S		DE,(IX +QCB.Message_Count)
			SBC		HL,DE
			CPL						;set failure XDOS return code FF
			JP		Z,Dispatcher.ADL

			CALL.IL		DoWriteQueue
			EI
			SUB		A,A				;just returned from Dispatcher, no need to CALL Diaptcher again from here
			RET.L						;return to the entity that made a System CALL to XDOS



	IF	NewFlagLogic


SystemFlagTable:	blkl	15,00					;flag table is now in system bank and supports 24 bit addresses

	public		DoFlagWait,DoFlagSet

;	Function 132	Flag Wait

;	The purpose of DoFlagWait is to wait until a specified flag has been set before continuing execution. If the flag is already set, CPU freezes in place here

;	Enter:	IYL = flag #		This routine is only called from XDOS


DoFlagWait:		LD		BC,000000	
			LD		C,IYL
			LD		(DispatchParameters.24),BC

			LD		IY,SystemFlagTable
			ADD		IY,BC
			ADD		IY,BC
			ADD		IY,BC
			ADD		IY,BC				;IY -> flag entry for this flag
			BIT		0,(IY +3)
			JR		NZ,$				;freeze CPU here if this proces was already flag waiting ALTERNATIVE: JR   NZ,ExitRegion

			SET		0,(IY +3)

			LD.S		(IX +PD_Status),Flag_Waiting	;change this process status to flag waiting

			LD		(IY +0),IX			;insert this PD address into the flag table
			JP		Dispatcher.ADL


;	Function 133	Flag Set

;	The purpose of DoFlagSet is to set the specified flag. If a process was waiting for the flag to be set, it is placed
;	on DispReadyList. If the flag is already set, the boolean flag overrun is set true.

;	Enter:	IYL = flag #:		If the flag isn't already set, CPU freezes in place here

;	Note that Interrupt routines Set Flags and CALL this routine. Interrupt routines set Process Status to "Dispatch"
;	by practice and for cycle efficeincy reasons, this routine is called directly from interrupt routines, it still supports being called from XDOS


DoFlagSet:		LD		BC,000000	
			LD		C,IYL
			LD		IY,SystemFlagTable
			ADD		IY,BC
			ADD		IY,BC
			ADD		IY,BC
			ADD		IY,BC				;IY -> flag entry for thisflag
			BIT		0,(IY +3)
			JR		NZ,$F				;freeze CPU here if the entry wasn't flag waiting Alternative:	RET.L		Z

			SET		7,(IY +3)

			RET.L

$$:			RES		0,(IY +3)			;clear FlagWaiting status

			LD		IY,(IY +0)			;pick up the PD address from the table entry
			LD.S		(IY +PD_Status),Ready_To_Run	;change its status from Flag Waiting to Ready To Run

			LD.SIS		HL,(DispReadyList & %FFFF)	;the PD adr inside DispReady list		
			LD.SIS		(IY +PD_Link),HL		;is now plugged into the awakened PD

			LD.SIS		(DispReadyList & %FFFF),IY	;(DispReadyList) has the adr of the PD that was waiting for this flag to occur (from the table
			RET.L	


	ELSE

;	Function 132	Flag Wait

;	The purpose of DoFlagWait is to wait until a specified flag has been set before continuing execution. If the flag is already set, no waiting occurs.
;	If a process is already waiting for the same flag, no waiting occurs and the boolean flag under run is set true.

;	Enter:	BC = flag #		Exit:	A = return code: 00 = success, FF = failure

;	if table entry = FFFF, then this means that this flag isn't already Flag Waiting


	public		DoFlagWait

DoFlagWait:		LD		C,IYL
			LD		B,00
			LD		HL,SystemFlags
			ADD		HL,BC
			ADD		HL,BC
			DI
			LD.S		DE,(HL)
			LD		A,%FF
			CP		A,D
			JP		NZ,ExitRegion			;LE372	high byte of table entry is NOT = FF

			DEC		A
			CP		A,E
			JR		Z,$F				;table entry = FFFE

			INC		A
			CP		A,E
			JP		NZ,ExitRegion			;LE372 fall through if table entry  = FFFF

			LD.S		(IX +PD_Status),Flag_Waiting	;mark this PD as waiting for a Flag to be set and doesn't need CPU
			LD		(DispatchParameters.24),BC
			JP 		Dispatcher.ADL			;go Dispatch so that this Process will be suspended

$$:
			LD.S		(HL),%FF
			JP		ExitRegion


;	Function 133	Flag Set

;	The purpose of DoFlagSet is to set the specified flag. If a process was waiting for the flag to be set, it is placed
;	on DispReadyList. If the flag is already set, the boolean flag overrun is set true.

;	Enter:	C = flag #		Exit:	A = return code: 00 = success, FF = failure

;	Note that Interrupt routines Set Flags and CALL this routine. Interrupt routines set Process Status to "Dispatch"

		public		DoFlagSet

DoFlagSet:		LD		C,IYL
			LD		B,00
			LD		HL,SystemFlags
			ADD.S		HL,BC
			ADD		HL,BC
			LD.S		DE,(HL)				;DE = PD adr or status

			LD		A,%FF
			CP		A,D
			JR		Z,$F				;high byte is FF

			LD		C,A
			LD		B,A
			LD.S		(HL),BC				; write FFFF into table entry

			LD.SIS		HL,(DispReadyList & %FFFF)
			EX		DE,HL				;HL = PD adr pulled from table,  DE = (DispReadyList)
			LD.S		(HL),DE				;inserting the PD from DispReadyList into PD_Link of PD pulled from table

			LD.SIS		(DispReadyList & %FFFF),HL	;DispReadyList now points to SystemFlags table entry that has this PD
			INC		HL
			INC		HL
			LD.S		(HL),Ready_To_Run		;mark the PD as ready for CPU
			RET.L


$$:			CP		A,E
			JR		NZ,$F				;low byte is NOT FF, go 

			LD.S		(HL),%FE			;table entry was FFFF
			RET.L


$$:			DEC		A
			CP		A,E
			LD		A,%FF
			RET.L						;entry is FF00

	endif
;		Absolute Memory Request

;	Function 128

;	Enter:	IY -> Memory Decriptor to copy allocated Bank to, if one is found unallocated

DoAbsMemReq:		DI
			LEA		DE,IY +MD_Base			;get DE ready to copy the found Bank to	.ADL
			LD		IY,MemSegTable
			LD		B,NumMemSegs -1			;first checked bank is Bank 1

$$:			LEA		IY,IY +4			;advance to the next element in MemSegTable
			BIT.S		7,(IY +MD_Attribute)		;test bit 7 to see if this memory segment is already allocated
			JR		Z,Found_an_Unallocated_Bank

			DJNZ		$B				;keep looping until an unallocated Bank is found or the entire table is searched

			CALL.IL		ExitRegion

			LD		A,0FFh				;Failure
			RET.L


Found_an_Unallocated_Bank:
			SET.S		7,(IY +MD_Attribute)		;mark it allocated

			LD.S		A,(IY +MD_Bank)
			LD.S		(IX +PD_MemSeg),A		;note in the PD the Bank # we own

			LEA		HL,IY +0			;make HL point to the found element in MemSegTable
			LD		BC,4
			LDIR.S

			CALL.IL		ExitRegion

			SUB		A,A				;Success
			RET.L


;		Memory Free

;	Function 130		Enter:	IY -> Memory Decriptor

DoMemoryFree:
			LD.S		A,(IY +MD_Bank)			;get Bank # in A

			LD		B,NumMemSegs -1
			LD		IY,MemSegTable
LoopAgain:
			LEA		IY, IY +4			;advance to the next element in the table
			CP.S		A,(IY +MD_Bank)
			JR		Z,Match

			DJNZ		LoopAgain

			RET.L

Match:
			RES.S		7,(IY +MD_Attribute)		;mark this Bank as unallocated
			RET.L


;		Attach Console

;	Function 146	Execution begins here from the Dispatcher, after PD_status is set to "Attach Console"
;			Console Attach table entries consist of addresses of Process Descriptors


;	The purpose of this Attach Console Procedure is to attach a console to the caling process. The console to attach is obtained from the process
;	descriptor. If the console is already attached to the process or if the console is not attached to any process, The process is given the console
;	and is then placed on the Dispatch Ready List. If the console is already attached to another process, the current process is placed
;	on the Console Queue.




;			Enter:	IX -> PD

	if	NewConsoleMgmtLogic

AttachConsole:		LD		BC,%00000F			;0F will be used to mask off the list device
			LD.S		A,(IX +PD_List_Console)
			AND		A,C
			LD		C,A				;Console index in BC; masked Console in A for later

			LD		HL,ConAttachTable		;now no longer in Common Bank and supports 24-bit adresses		
			ADD		HL,BC
			ADD		HL,BC
			ADD		HL,BC				;HL -> table entry ... 3 bytes per entry

			LD		BC,(HL)				;BC = (table entry)

			EX		DE,HL				;DE = pointer to table entry

			LEA		HL,IX +PD_Link			;copy PD into HL previous ADD cleared Carry flag
			CP		A,A
			SBC		HL,BC				;test if table entry matches the target PD
			JR		Z,$F				;PDs match so the Console is already attached to this PD

			CP		A,A
			SBC		HL,HL				;clear HL to 0000

			SBC		HL,BC				;is the console table entry 0000 ?
			JR		NZ,ConEntryNonZero		;entry is non-zero which means the console belongs to another process

			EX		DE,HL
			LD		(HL),IX				;since the entry was 0000, yes, the table entry is available; stash the PD in the table


;	insert the current process into the Dispatcher Ready List

$$:
			LD.SIS		HL,(DispReadyList & %FFFF)	;get the PD address from DispReadyList
			LD.S		(IX +PD_Link),HL		;and write it to the target PD's PD_Link		

			LD.SIS		(DispReadyList & %FFFF),IX	;write the pointer to target PD to DispReadyList
			RET.L


;	Since the console belongs to a different process, place the current process onto the Console Queue

ConEntryNonZero:	LEA		IY,IX +PD_Link			;copy target PD address to IY as required by Insert_PD_by_priority routine
			LD		IX,ConsoleQueue
			LD		E,A
			LD		D,00				;build ConsoleQueue index in DE
			ADD		IX,DE
			ADD		IX,DE
			ADD		IX,DE				;IX = -> ConsoleQueue, IY -> PD
			JP		Insert_PD_by_priority		;insert this PD into ConsoleQueue



	else
AttachConsole:		LD		BC,%00000F			;0F will be used to mask off the list device
			LD.S		A,(IX +PD_List_Console)
			AND		A,C
			ADD		A,A				;multiply by 2 because table entrie are 2 bytes
			LD		C,A				;Console index in BC; masked Console in A for later

			LD		HL,ConAttachTable
			ADD.S		HL,BC				;HL -> table entry
			LD.S		BC,(HL)				;BC = table entry

			EX		DE,HL				;DE = pointer to table entry

			LEA		HL,IX +PD_Link			;copy IX into HL previous ADD cleared Carry flag
			CP		A,A
			SBC.S		HL,BC				;test if table entry matches the target PD
			JR		Z,$F				;PDs match so the Console is already attached to this PD

			CP		A,A
			SBC		HL,HL				;clear HL to 0000

			SBC.S		HL,BC				;is the entry 0000 ?
			JR		NZ,ConEntryNonZero		;entry is non-zero

			EX		DE,HL				;recover the table entry pointer into HL
			LD.S		(HL),IX				;since the entry was 0000, yes, the table entry is available; stash the PD in the table


;	insert the current process into the Dispatcher Ready List
$$:
			LD.SIS		HL,(DispReadyList & %FFFF)	;get the PD address from DispReadyList
			LD.S		(IX +PD_Link),HL		;and write it to the target PD's PD_Link		

			LD.SIS		(DispReadyList & %FFFF),IX	;write the pointer to target PD to DispReadyList
			RET.L


ConEntryNonZero:	LEA		IY,IX +PD_Link			;copy target PD address to IY as required by Insert_PD_by_priority routine
			LD		IX,ConsoleQueue
			LD		E,A
			LD		D,00				;re-build Console index in DE
			ADD.S		IX,DE				;IX = -> ConsoleQueue, IY -> PD
			JP		Insert_PD_by_priority		;insert this PD into ConsoleQueue

	endif




		;DE need be preserved here

;	Detach Console

;	This is NOT Function 147, It s CALLed from the Dispatcher, Cli Process and ReleaseDevice only.

;	The purpose of this procedure is to detach the console from the calling process. After first checking to determine that the Console is attached to the process
;	invoking this detach request, the console is detached. The next waiting process is attached to the console and then it is placed on the Dispatch Ready List

;	Enter:	IX -> PD	



	if	NewConsoleMgmtLogic

DetachConsole:		LD		BC,%000F
			LD.S		A,(IX +PD_List_Console)
			AND		A,C
		;	ADD		A,A				;multiply by 2 because table entrie are 2 bytes
			LD		C,A				;Console index in BC; masked Console in A for later

			LD		HL,ConAttachTable
			ADD		HL,BC
			ADD		HL,BC
			ADD		HL,BC				;HL -> ConAttachTable entry
			LD		BC,(HL)				;BC = ConAttachTable table entry

			EX		DE,HL				;DE -> ConAttachTable entry

			LEA		HL,IX +0			;copy IX into HL previous AND cleared Carry flag
			SBC		HL,BC				;test if table entry matches the target PD
			RET.L		NZ				;PDs don't match, exit DetachConsole now

			LD		C,A
			LD		B,00				;re-build Console index in BC

			LD		HL,ConsoleQueue
			ADD		HL,BC
			ADD		HL,BC
			ADD		HL,BC				;HL -> Console Queue, DE -> Console Attach Table entry

			LD		BC,(HL)				;read in entry from inside Console Queue ... BC = (ConsoleQueue)
			EX		DE,HL				;DE -> Console Queue   HL -> ConAttachTable entry
			LD		(HL),BC				;write out that entry to the ConAttachTable slot

;			LD		A,B
;			OR		A,C

			CP		A,A
			SBC		HL,HL				;HL= 000000
			RET.L		Z				;if that entry is 0000, all done, exit DetachConsole now


		;	LD		L,C
		;	LD		H,B				;HL = (Console Queue) ->
			PUSH		BC
			POP		HL

			LD		BC,(HL)				;using Console Queue entry as a pointer, read into BC

			EX		DE,HL				;HL -> Console Queue
			LD		(HL),BC

			LD.SIS		HL,(DispReadyList & %FFFF)
			EX		DE,HL				;HL 
			LD.S		(HL),DE
	
			LD.SIS		(DispReadyList & %FFFF),HL
			INC		HL
			INC		HL
			LD.S		(HL),Ready_To_Run
			RET.L


	else



DetachConsole:		LD		BC,%000F
			LD.S		A,(IX +PD_List_Console)
			AND		A,C
			ADD		A,A				;multiply by 2 because table entrie are 2 bytes
			LD		C,A				;Console index in BC; masked Console in A for later

			LD		HL,ConAttachTable
			ADD.S		HL,BC				;HL -> ConAttachTable entry 
			LD.S		BC,(HL)				;BC = ConAttachTable table entry

			EX		DE,HL				;DE -> ConAttachTable entry

			LEA		HL,IX +0				;copy IX into HL previous AND cleared Carry flag
			SBC.S		HL,BC				;test if table entry matches the target PD
			RET.L		NZ				;PDs don't match, exit DetachConsole now

			LD		C,A
			LD		B,00				;re-build Console index in BC

			LD		HL,ConsoleQueue
			ADD.S		HL,BC				;HL -> Console Queue, DE -> Console Attach Table entry
			LD.S		BC,(HL)				;read in entry from inside Console Queue
			EX		DE,HL				;DE -> Console Queue
			LD.S		(HL),BC				;write out that entry to the ConAttachTable slot

			LD		A,B
			OR		A,C
			RET.L		Z				;if that entry is 0000, all done, exit DetachConsole now

			LD		L,C
			LD		H,B				;HL = (Console Queue) ->
			LD.S		BC,(HL)				;using Console Queue entry as a pointer, read into BC

			EX		DE,HL				;HL -> Console Queue
			LD.S		(HL),BC

			LD.SIS		HL,(DispReadyList & %FFFF)
			EX		DE,HL				;HL 
			LD.S		(HL),DE
	
			LD.SIS		(DispReadyList & %FFFF),HL
			INC		HL
			INC		HL
			LD.S		(HL),Ready_To_Run
			RET.L

	endif

;	Function 149	Assign Console

;	The pupose of the Assign Console procedure is to attach a specified console to a specified process. The process threads are traversed through from
;	the thread root to find a match between the name passed as a parameter and the proces name.

;	Enter:		IY -> Assignment Parameter Block

;	an Assignment Paramter Block looks like this:

;	db	00		Console #
;	db	"PDname  "	8 byte Process Name
;	db	00		pass/fail boolean whether this Assign Console operation was successful or not. 00 = success


DoAssignConsole:	LD		IX,ThreadRoot -PD_Thread 	;use ThreadRoot because all PDs will be searched
			DI
NextThread:
			LD.S		IX,(IX +PD_Thread)		;the first time through this loop (ThreadRoot) is read
			LD		A,IXL
			OR		A,IXH
			JP		Z,FailureExit			;at end of linked list


;	compare Name strings between the entered APB and a Process Descriptor

			LD		B,8				;8 characters in a name
			LEA.S		HL,IX +PD_name_0
			LEA.S		DE,IY +APB_Name			;DE points to first character of the name in the APB

TestOneChar:
			LD.S		A,(DE)
			SUB.SIL		A,(HL)

			INC		DE
			INC		HL
			JR		Z,CharMatched			;a single character match between the name in the PD and the APB

			AND		A,7Fh				;try masking off the high bit
			JR		NZ,NextThread			;since one character match has failed, try the next PD

CharMatched:		DJNZ		TestOneChar			;masking off the high bit made it match


;	fall through if all 8 characters of the names match

			LD		A,%0F
			AND.S		A,(IY +APB_Console)		;read in Console # from APB and mask off List #
			LD		C,A				;stash in C for use as an index, B = 00 from DJNZ, BC = index of onsole number from APB

			LD.SIS		IY,(ReadyListRoot & %FFFF)
			LD		A,%F0
			AND.S		A,(IY +PD_List_Console)		;get the console number of the currently running process
			RRCA
			RRCA
			RRCA
			RRCA	
			ADD		A,A				;first step in building an index into the List Attach Table

			LD		HL,ListAttachTable
			LD		E,A
			LD		D,00				;DE = index based on the console nuber of the currently running process
			ADD.S		HL,DE
			LD.S		DE,(HL)				;read into DE the PD stored in the List Attach Table

		;	LD		A,E				;index into ListAttachTable and read in the value for list device that matches the PD
		;	CP		A,IYL
		;	JR		NZ,StorePD			;PD doesn't match

		;	LD		A,D				;matched, now compare to B
		;	CP		A,IYH
	      	;	JR		NZ,StorePD			;PD doesn't match. is it because the table says it is allocated?

			PUSH		HL
			LEA		HL,IY +0
			CP		A,A
			SBC.S		HL,DE
			POP		HL
			JR		NZ,StorePD			;PD doesn't match. is it because the table says it is allocated?

			LD.S		(HL),IX				;our PD matches the PD stored in the List Attch Table

StorePD:		LD		HL,ConAttachTable
			ADD.S		HL,BC
			ADD.S		HL,BC				;build an index according to the Console #

			LD.S		(HL),IX				;store PD that name-marched in ConAttachTable

			LD		HL,ConsoleQueue
			ADD.S		HL,BC
			ADD.S		HL,BC				;build an index according to the Console #
			JR		$F

NextLink:
			LD.S		HL,(HL)				;advance to the next PD and try another match
$$:
			LD.S		DE,(HL)				;read in the entry for this console from ConsoleQueue
			LD		A,E
			OR		A,D
			JR		Z,GoodExit			;entry is 00000,exit with success status

		;	LD		A,E
		;	CP		A,IXL
		;	JR		NZ,NextLink			;entry doesn't match PD

		;	LD		A,D
		;	CP		A,IXH
		;	JR		NZ,NextLink


			PUSH		HL
			CP		A,A
			SBC		HL,HL
			SBC.S		HL,DE
			POP		HL
			JR		NZ,NextLink

			EX		DE,HL				;...entry matches PD	HL = Queue entry,  DE Queue index
			LD.S		BC,(HL)				;read in the link to the next PD and stash it in ConsoleQueue
			EX		DE,HL				;HL = Queue index, DE = Queue entry,  

			LD.S		(HL),BC				;store it in the Queue table
		
			LD.SIS		HL,(DispReadyList & %FFFF)
			LD.S		(IX +PD_Link),HL
			LD.SIS		(DispReadyList & %FFFF),IX

			SUB		A,A				;AF will be same after Dispatch
GoodExit:	
	;	LD.S		A,(IY +APB_Console)
	;	LD		(IX +PD_List_Console),A

			JP		Dispatcher.ADL


FailureExit:		EI						;end of Thread linked list. Ran out of possibilities. Exit with failure status
			CPL
			LD		L,A
			RET.L


;	BC = PD.adr

LE5A1:			LD		A,%F0
			AND		A,(IX +PD_List_Console)
			RRCA
			RRCA
			RRCA
			RRCA
			LD		E,A
			LD		D,00			;DE = index of list # for indexing into List Attach Table

			LD		HL,ListAttachTable
			ADD.S		HL,DE
			ADD.S		HL,DE

		;	LD.S		A,(HL)
		;	CP		A,C
		;	RET.L		NZ

		;	INC.S		HL
		;	LD.S		A,(HL)
		;	CP		A,B
		;	DEC.S		HL
		;	RET.L

			LEA		BC,IX +PD_Link
			LD		DE,(HL)
			EX		DE,HL
			CP		A,A
			SBC.S		HL,BC
			LD		DE,HL
			RET


AttachList:		CALL		LE5A1

			JR		Z,$F

			LD.S		A,(HL)
			INC.S		HL
			OR.S		A,(HL)
			JR		NZ,LE5DA

			LD.S		(HL),BC

$$:
			LD.SIS		DE,(DispReadyList & %FFFF)

			LD		H,B
			LD		L,C
			LD.S		(HL),DE

			LD.SIS		(DispReadyList & %FFFF),HL
			RET.L


LE5DA:			LD		HL,ListQueue
			ADD.S		HL,DE
			ADD.S		HL,DE
;			LD		D,B
;			LD		E,C
;			LD		B,H
;			LD		C,L

			LD		IYL,C
			LD		IYH,B
			LD		IX,HL			;PUSH	HL, POP	IX

			JP		Insert_PD_by_priority		;does DE and/or BC need to be preserved here?

DetachList:
			CALL		LE5A1

			RET.L		NZ

			PUSH		HL

			LD		HL,ListQueue
			ADD.S		HL,DE
			ADD.S		HL,DE

			POP		DE

			LD.S		A,(HL)
			LD.S		(DE),A
			LD		C,A
			INC.S		HL
			INC.S		DE
			LD.S		A,(HL)
			LD.S		(DE),A
			LD		B,A
			OR		A,C
			RET.L		Z


			LD.S		A,(BC)
			DEC.S		HL
			LD.S		(HL),A
			INC.S		BC
			LD.S		A,(BC)
			INC.S		HL
			LD.S		(HL),A
			LD.SIS		HL,(DispReadyList & %FFFF)
			LD		A,H
			LD.S		(BC),A
			DEC.S		BC
			LD		A,L
			LD.S		(BC),A
			LD		H,B
			LD		L,C
			LD.SIS		(DispReadyList & %FFFF),HL
			INC.S		HL
			INC.S		HL
			LD.S		(HL),Ready_To_Run
			RET.L




;	print cr,lf and message

CRLFprintB.ADL:		PUSH		BC
			LD		HL,SystemDataPage
			LD.SIS		A,(PnameAPB & %FFFF)
			ADD		A,128
			LD		L,A
			LD.S		(HL),00
			CALL.IL		CRLFtoConsole.ADL

			POP		BC


;	print string to console

PrintStringOut.ADL:	LD		D,B
			LD		E,C
			LD		C,9				;PrintString
			CALL.IS		Xbdos.Z80 & %FFFF
			RET.L


;	send CR,LF to console

CRLFtoConsole.ADL:	LD		C,'M' -64
			CALL.IL		ConsoleOutput.ADL

			LD		C,'J' -64

;	console output

ConsoleOutput.ADL:	LD		E,C
			LD		C,2				;ConOutput
			CALL.IS		Xbdos.Z80 & %FFFF
			RET.L


;	These XDOS variables are in System Bank and never move from C0xxxx. Never use MBASE 16 bit instructions to reference


	public		ReadyListRoot.24

ReadyListRoot.24	dw24		IdlePD
UserBankPntr.24		dw24		000000
DispatchParameters.24:	dw24		000000				;Z80 and ADL references
InDispatcher.24:	db		00				;Z80 and ADL references

			ds		90
DispStack_SPL:



	section		Common_Bank

;	terminate user
	
	.assume		ADL = Z80_mode

TerminateUser:		LD		C,143				;Terminate Process
			LD		DE,0000
			JP.LIL		Xdos.ADL


;	Begin DATAPG.ASM	System Data section

	public		SystemData,ReadyListRoot,ConAttachTable,Hour,Min,Sec,MemSegTable,ListAttachTable,DispStack

			ds		50
DispStack:									;SPS stack for Dispatcher


;	XDOS Internal Data Segment

SystemData:
Date:			ds		2					;original date was 05D5h, now date is filled in by the CPU's RTC
Hour:			ds		1
Min:			ds		1
Sec:			ds		1
ReadyListRoot:		dw		IdlePD & %FFFF				;beginning of the linked list of running processes. ReadyListRoot always contains the PD of the currently running process
DelayListRoot:		dw		0000
DispReadyList:		dw		0000
			dw		0000					;PollListRoot(not needed, not supported)
			dw		0000					;unused "SwapListRoot" -per DRI
QueueListRoot:		dw		0000					;MxProcCqcb
ThreadRoot:		dw		0000
NumConsoles:		db		NumOfConsoles
ConAttachTable:		blkw		16,0000					;16 16-bit entries
ConsoleQueue:		blkw		16,0000
			db		NumOfFlags				;number of flags supported
SystemFlags:		blkw		32,-1					;32 16 bit entries

			db		NumMemSegs
MemSegTable:		db		00,CommonBankHighByte,%80,00		;bit 7 of 80h indicates Bank is allocated
			db		00,CommonBankHighByte,00,01
			db		00,CommonBankHighByte,00,02
			db		00,CommonBankHighByte,00,03
			db		00,CommonBankHighByte,00,04
			db		00,CommonBankHighByte,00,05
			db		00,CommonBankHighByte,00,06
			db		00,CommonBankHighByte,00,07
PD_table:		ds		416					;space is exact per original MP/M so that MPMSTAT works There is room for 6 user app PDs.
Nmblst:			db		NumOfList
ListAttachTable:	blkw		16,0000
ListQueue:		blkw		16,0000
