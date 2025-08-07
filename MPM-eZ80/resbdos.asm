		title	MP/M II	Resident Portion of Banked Bdos
	nolist
	include		OSequates.inc
	list

	external	Xdos.ADL, XdosIX.ADL,ReadyListRoot, ConsoleStatusADL, ConsoleInputADL, ConsoleOutputADL, ReadyListRoot.24

	section		System_Bank


;	create MXDisk mutual exclusion queue	this section must reside in System Bank

	public		ResBdosInit.ADL
	.assume		ADL = ADL_mode

ResBdosInit.ADL:	LD		C,134				;Make Queue
			LD		DE,DiskCqcb
			CALL.IL		Xdos.ADL

			LD		C,139				;Write Queue
			LD		DE,MXDisk
			CALL.IL		Xdos.ADL


;	create MXList mutual exclusion printer queue

			LD		C,134				;Make Queue
			LD		DE,ListCqcb
			JP		Xdos.ADL


;	Main Entry Points for Operating System Services


;	Arrive here by using an unsufficed CALL instruction from 16-bit Z80-mode code from applications, interrupt service routines or OS code

;	Enter:		C = BDOS/XDOS Function #	DE = any passed paramters

	section		Common_Bank					;this Z80 code goes in Common Bank
	public		Xbdos

	.assume		ADL = Z80_mode

;Xbdos_breakpoint:


Xbdos:			LD.LIL		IX,(ReadyListRoot.24)

			LD		A,C
			CP		A,12				;test for <12
			JP		C,CnsFunc & %FFFF		;jump if console I/O

			CP		A,104
			JR		NC,CALL_Xdos			;Functions 104 and higher go to XDOS

			CP		A,26				;setDMA ?
			JR		NZ,Bdos2			;Function >26

			INC		DE				;incr DMA address
			LD		A,E
			OR		A,D
			JR		Z,Bdos1				;if 0, it is Flush

			DEC		DE				;reset to original DMA value

Bdos1:			LD		(IX +PD_DMA),DE
			RET


;	Arrive here by using a CALL.IS instruction from 24-bit ADL-mode code from applications, interrupt service routines or OS code

;	Enter:		C = BDOS/XDOS Function #	DE = any passed paramters

	public		RESBDOSbase, Xbdos,Xbdos.Z80

RESBDOSbase:
Xbdos.Z80:		CALL		Xbdos & %FFFF


	;		CP		A,L
	;		JR		NZ,$

			LD		L,A

	;		LD		C,A
	;		LD		A,B
	;		CP		A,H
	;		LD		A,C
	;		JR		NZ,$

			LD		B,H

			RET.L

CALL_Xdos:
			CALL.IL		Xdos.ADL			;externally referencable so that XDOS can use this
			RET


InvalidFuncReq:		LD		HL,%FFFF
			LD		A,L
			RET


;	disk system calls 

Bdos2:			CP		NdF +1				;see if standard disk stuff
			JR		C,OKdF				;function <= NdF

			CP		A,100
			JR		C,InvalidFuncReq		;Ndf < function < 100 

			CP		NxDf +1
			JR		NC,InvalidFuncReq		;function > NxDf


;                standard DISK I/O

OKdF:			CP		A,47				;see if Chain To Program
			JP		Z,Chain & %FFFF

			PUSH		DE				;save FCB
			PUSH		BC				;save function
			BIT		7,(IX +PD_name_3)		;test for name(3) off (test live keyboard)
			CALL		Z,Func11 & %FFFF		;do a dispatch or constat/ simu live console with constat


;	if not supressing abort, then reset ^C flag in Bdos

			LD.LIL		IX,(ReadyListRoot.24)		;this needs to be loaded again in case the call to Func11 was made
			BIT		7,(IX +PD_name_7)		;test no abort bit
			JR		NZ,GetDiskControl		;not in BDOS

			RES		7,(IX +PD_name_6)		;unset abort attempt bit
			SET		7,(IX +PD_name_1)		;do not allow abort when in Bdos


;	test search for first / obtain entry by reading MXDisk

GetDiskControl:		LD		C,137				;Read Queue
			LD		DE,MXDisk & %FFFF
			CALL.IL		Xdos.ADL

			OR		A,A
			JR		NZ,$				;freeze in plae here if ever we get a failed response


;	from here on re-entrancy not required
;	setup and jump to banked Bdos

			POP		BC				;recover system function call number
			POP		DE				;recover function call passed paramter, commonly an FCB

			LD		(EntSP & %FFFF),SP		;save user SPS
			LD		SP,BnkBdosStack & %FFFF		;stack protected by MXDisk
			LD.LIL		IX,(ReadyListRoot.24)		;this needs to be loaded again


;	perform the required buffers from the user in common memory

			LD		A,C
			CP		A,17				;test if search for first
			JR		NZ,SkipSrch

			LD		(IX +PD_SearchA),DE		;goes in process descriptor
			JR		SkipSrchNxt


;                test search for next

SkipSrch:		CP		A,18				;see if search next
			JR		NZ,SkipSrchNxt

			LD		DE,(IX +PD_SearchA)		;get FCB pointer


;       test for standard disk I/O functions
;	read in bits from a table that manages copying data between Common and BNKBDOS

SkipSrchNxt:		LD		HL,DfcTbl -12 & %FFFF		;initial vector table
			CP		A,100				;compare with 64h
			JR		C,NormalCPM

			LD		HL,XdFcTbl -100 & %FFFF		;point to functions 100 and above


;             do disk I/O from vectors here

NormalCPM:		LD		B,00				;System Function call # is in C
			ADD		HL,BC				;point HL to disk I/O table
			LD		B,(HL)				;read byte from table into B
			LD		A,C				;copy of function in C


;	save DfTbl item, info and funtion

			PUSH		BC				;save disk function byte in B
			PUSH		DE				;save passed paramter, probably an FCB

			BIT		0,B
			JR		NZ,CpyDmain

			BIT		1,B
			JR		NZ,CpyCdMain

			BIT		2,B
			JR		NZ,CpyFcbIn0
			JR		NoCpyIn


;	move 16 bytes to local buffer

CpyCdMain:		CALL		SetDmaBufAix & %FFFF

			LD		DE,CommonDma & %FFFF
			LD		BC,16
			LDIR

			JR		CpyFcbIn0


;	move record into directory buffer

	external	DirBuf

CpyDmain:		CALL		SetDmaBufAix & %FFFF

			LD		DE,DirBuf & %FFFF
			LD		BC,128
			LDIR


;	move block from DMA

CpyFcbIn0:		POP		HL
			PUSH		HL				;re-get the FCB or DMA


;	get user FCB to master FCB

CpyFcbIn:		LD		DE,CommonFcb & %FFFF
			LD		BC,36
			LDIR

			LD		DE,CommonFcb & %FFFF
			LD		C,A


;	test for next file operation

NoCpyIn:		LD		B,00
			CP		A,41				;see if test & write record
			JP		Z,Shell & %FFFF			;note function is still in A

			LD		A,(IX +PD_MultiSec_Count)
			DEC		A
			JR		Z,BdosE2			;only one file sector

			LD		HL,MultFxs & %FFFF
			LD		A,C
			LD		BC,5
			CPIR

			LD		C,A
			LD		B,1
			JP		Z,Shell & %FFFF


;	pass function to BNKBDOS

BdosE2:			CALL		BankBdos & %FFFF			;local routine does details


;	check to see what post-BNKBDOS function call copying needs to be performed		do block move or queue function

BdosE3:			POP		DE				;restore Fcb address
			POP		BC				;restore DfcTbl byte & function #
	;	LD	A,B
	;	RLA				;test bit 7
	;	JR	C,DmaCpyOut

			BIT		7,B
			JR		NZ,DmaCpyOut

	;	RLA				;test bit 6
	;	JR	C,CdmaCpyOut

			BIT		6,B
			JR		NZ,CdmaCpyOut

			LD		HL,CommonFcb & %FFFF
	;	RLA				;test bit 5

			BIT		5,B

			PUSH		BC				;save a copy on the stack
			LD		BC,33
	;	JR	C,CpyOutCmn

			JR		NZ,CpyOutCmn			;return to user stack after LDIR prevents extra stack PUSH from being a problem
			POP		BC

	;	RLA				;test bit 4
	;	JR	NC,NoCpyOut

			BIT		4,B
			JR		Z,NoCpyOut

			LD		A,C
			CP		A,105				;Get Time system call
			LD		BC,4
			JR		Z,CpyOutCmn

			CP		A,107				;Return Serial Number system call
			LD		C,6
			JR		Z,CpyOutCmn

			LD		C,36				;Set Random Record system call
			CP		A,15
			JR		Z,CpyOut1

			CP		A,22				;Make File system call
			JR		NZ,CpyOutCmn


;	test extent

CpyOut1:		DEC		C				;C = 35
			LD		A,(CommonFcb +12 & %FFFF)
			BIT		7,A				;test extent number
			JR		NZ,CpyOutCmn

			LD		C,33
			JR		CpyOutCmn


;	Common Dma Copy Out

CdmaCpyOut:		CALL		SetDmaBufA & %FFFF
			LD		HL,CommonDma & %FFFF
			LD		DE,(DmaBufA & %FFFF)
			LD		BC,3
			JR		CpyOutCmn


;	move directory buffer to active DMA

DmaCpyOut:		LD		HL,DirBuf & %FFFF
			LD		DE,(DmaBufA & %FFFF)
			LD		BC,128

CpyOutCmn:		LDIR


;	queue and end

NoCpyOut:		LD		SP,(EntSP & %FFFF)		;user stack restored
			LD		HL,(Aret & %FFFF)

Release1:		PUSH		HL
			LD		C,139				;Write Queue
			LD		DE,MXDisk & %FFFF
			CALL.IL		Xdos.ADL			;release MXDisk

			OR		A,A
			JR		NZ,$				;freeze here if ever we get a fault return


;	if in Bdos, (flag on), check for abort spc process flag

			LD		IX,(ReadyListRoot & %FFFF)
			BIT		7,(IX +PD_name_1)
			JR		Z,FuncDone			;if not in BDOS

			RES		7,(IX +PD_name_1)

			BIT		7,(IX +PD_name_6)
			RES		7,(IX +PD_name_6)
			CALL		NZ,Reboot & %FFFF		;if abort attempted


;			LD		(IX +PD_Status),Dispatch
;			CALL.IL		Dispatcher.ADL


;	end current operation

FuncDone:		POP		HL
			LD		A,L
			LD		B,H				;BA = HL = Aret
			RET


;	got to get to BNKBDOS to do file operations

	external	BNKBDOSentry,SelectMemoryAlt

BankBdos:		PUSH		DE
			PUSH		BC				;save info and function
			LD		A,(IX +PD_MemSeg)
			LD		(UserMemSeg & %FFFF),A
			XOR		A,A				;set MemSeg to 0 (MemSeg # 00 must be bank 0 because that's where BNKBDOS code is)
			CALL		ExtBnkSwt & %FFFF

			POP		BC
			POP		DE


;	LD	A,(IX +PD_Priority)
;	CP	A,255
;	JR	Z,$F			;skip if Idle process


;	LD	(PrioritySave & %FFFF),A

;	LD		(IX +PD_Priority),254
		
$$:			PUSH		IX
			CALL		BNKBDOSentry & %FFFF		;go to BNKBDOS.ASM

			POP		IX				;recover Recover pointer to active Process Descriptor

;	LD	A,254
;	CP	A,(IX +PD_Priority)
;	JR	NZ,$F

;	LD	A,(PrioritySave & %FFFF)
;	LD		(IX +PD_Priority),A

$$:			LD		(Aret & %FFFF),HL
			LD		A,(UserMemSeg & %FFFF)		;switch bank back

	external	ExitRegion

;	select memory Bank

ExtBnkSwt:		DI						;interrupts can't be enabled during this transition
			LD		(IX +PD_MemSeg),A		;each CALLer CALLed GetMemSeg first which set up IX

			CP		A,%FF
			CALL.IL		NZ,SelectMemoryAlt		;change bank unless Resident process

			CALL.IL		ExitRegion			;this insures interrupts won't be re-enabled if in Dispatch

			RET



;	get current memory segment index

;	public		XgetMemSeg					;CALLed from BNKBDOS. it uses this to interrogate the User Bank of the process requesting its services

;XgetMemSeg:		LD		A,(UserMemSeg & %FFFF)
;			RET



	external	XremoveFiles					;in BNKBDOS
	public		RemoveFiles.Z80					;CALLed by XDOS

RemoveFiles.Z80:	CALL		RemoveFiles & %FFFF		;use this when CALLing from System Bank
			RET.L


RemoveFiles:		LD		IXL,C
			LD		IXH,B				;IX = DispPDadr
			LD		A,(IX +PD_MemSeg)		;get this current process' memory bank #

			PUSH		AF				;save MemSeg value
			XOR		A,A
			CALL		ExtBnkSwt & %FFFF		;doesn't modify BC

			PUSH.L		IX
			PUSH.L		IY
			CALL		XremoveFiles & %FFFF		;get BNKBDOS to release any files on the lock list

			POP.L		IY
			POP.L		IX
			POP		AF				;recover MemSeg value
			JR		ExtBnkSwt			;IX


;	check for process termination / intercept XIOS boot to switch banks

	public		ExtReboot					;used only by BNKBDOS in aborting a process

ExtReboot:		LD		IX,(ReadyListRoot & %FFFF)

			LD		A,(UserMemSeg & %FFFF)
			CALL		ExtBnkSwt & %FFFF		;was ExtBnkSwtIX

			LD		HL,%FFFF
			LD		(Aret & %FFFF),HL
			LD		SP,(EntSP & %FFFF)		;restore user's stack  SP here is *SUSPECT*

			CALL		Release1 & %FFFF		;release MXDisk

			LD		A,(UserMemSeg & %FFFF)
			OR		A,A
			RET		Z

			INC		A
			RET		Z				;don't terminate if a sys process


;	system reset

Reboot:			LD		A,(IX +PD_MemSeg)
			OR		A,A
			RET		Z				;we don't allow aborts of system processes

			INC		A
			RET		Z				;we don't allow aborts if resident

			BIT		7,(IX +PD_name_7)		;look at name(7) to see if the user process is unabortable
			RET		NZ


			LD		C,143				;terminate process
			LD		DE,0000
			JP.LIL		XdosIX.ADL


;	BDOS disk function service call preperatory and ending operation table

DmaIn			equ		00000001b			;DMA copy on entry
CDmaIn			equ		00000010b			;copy 1st 16 bytes of DMA to
FcbIn			equ		00000100b			;FCB copy on entry, common DMA on entry
DmaOut			equ		10000000b			;DMA copy on exit
CdmaOut			equ		01000000b			;copy 1st 2 | 3 bytes of CommonDma to DMA on exit
									;2 if unlocked open; 3 if Get Disk Free Space
FcbOut			equ		00100000b			;FCB copy on exit
PfcbOut			equ		00010000b			;random FCB copy on exit


DfcTbl:			db		00				;12  Return Version Number
			db		00				;13  Reset Disk System
			db		00				;14  Select Disk
			db		FcbIn | PfcbOut | CDmaIn	;15  Open File
			db		FcbIn | FcbOut			;16  Close File
			db		FcbIn | DmaIn | DmaOut		;17  Search First
			db		FcbIn | DmaIn | DmaOut		;18  Search Next
			db		FcbIn | FcbOut | CDmaIn		;19  Delete File (FcbOut added since V2.0 source by DRI)
			db		FcbIn | FcbOut			;20  Read Sequential
			db		FcbIn | FcbOut			;21  Write Sequential
			db		FcbIn | PfcbOut | CDmaIn	;22  Make File
			db		FcbIn | FcbOut | CDmaIn		;23  Rename File (FcbOut added since V2.0 source by DRI)
			db		00				;24  Return Login Vector
			db		00				;25  Return Current Disk
			db		00				;26  Set Dma Address
			db		00				;27  Get ALLO address
			db		00				;28  Write Protect Disk
			db		00				;29  Get R/O vector
			db		FcbIn | FcbOut | CDmaIn		;30  Set File Attributes (FcbOut added since V2.0 by DRI)
			db		00				;31  Get Disk Param Address
			db		00				;32  Get/Set User
			db		FcbIn | FcbOut			;33  Read Random
			db		FcbIn | FcbOut			;34  Write Random
			db		FcbIn | PfcbOut			;35  Compute File Size
			db		FcbIn | PfcbOut			;36  Set Random Record
			db		00				;37  Drive Reset
			db		00				;38  Access Drive
			db		00				;39  Free Drive
			db		FcbIn | FcbOut			;40  Write Random With 00 Fill
			db		FcbIn | FcbOut			;41  Test and Write Record
			db		FcbIn | FcbOut | CDmaIn		;42  Record Lock
			db		FcbIn | FcbOut | CDmaIn		;43  Record Unlock
			db		00				;44  Set Multi-sector Count
			db		00				;45  Set Bdos Error Mode
			db		CdmaOut				;46  Get Disk Free Space
			db		FcbIn				;47  Chain To Program
			db		00				;48  Flush Buffers
			db		00				;49  CCP Chain Query (CP/M 3)
			db		FcbIn				;50  Direct XIOS Call (CP/M 3)
NdF			equ		($ -DfcTbl) +12

XdFcTbl:		db		FcbIn | CDmaIn			;100  Set Directory Label
			db		00				;101  Return Directory Label Data
			db		FcbIn | FcbOut | CDmaIn		;102  Read File XFCB
			db		FcbIn | CDmaIn			;103  Write or Update File XFCB
			db		FcbIn				;104  Set Current Date and Time
			db		FcbIn | PfcbOut			;105  Get Current Date and Time
			db		FcbIn				;106  Set Default Password
			db		FcbIn | PfcbOut			;107  Return Serial Number
NxDf			equ		($ -XdFcTbl) +100


;	get process DMA address from PD

SetDmaBufA:
SetDmaBufAix:		LD		HL,(IX +PD_DMA)			;Shell wants it in HL
			LD		(DmaBufA & %FFFF),HL
			RET


;	test and write entry

Shell:			LD		(FX & %FFFF),A
			CALL		SetDmaBufAix & %FFFF

			LD		(ShellDma & %FFFF),HL

			LD		A,(IX +PD_MultiSec_Count)
			LD		(ShellCnt & %FFFF),A
			LD		HL,ShellRtn & %FFFF
			PUSH		HL
			LD		A,B

			LD		HL,CommonFcb +33 & %FFFF	;;random rec#?
			LD		DE,ShellRR & %FFFF
			LD		BC,3
			LDIR

			LD		HL,(ShellDma & %FFFF)
			LD		(HoldDma & %FFFF),HL

			OR		A,A				;HL = .Dma
			JR		NZ,MultIO


;	finish write operation

			LD		DE,DirBuf & %FFFF
			LD		C,26				;SET DMA address function call
			CALL		BankBdos & %FFFF

			LD		A,(ShellCnt & %FFFF)		;?

TstWrt1:		PUSH		AF				;save PD extension
			LD		C,33				;read random rec
			CALL		Cbdos1 & %FFFF

			OR		A,A
			JR		NZ,ShellErr

			CALL		CompareRecs & %FFFF
	
			CALL		IncrRR & %FFFF

			LD		DE,0080h
			LD		HL,(ShellDma & %FFFF)
			ADD		HL,DE
			LD		(ShellDma & %FFFF),HL
			POP		AF
			DEC		A
			JR		NZ,TstWrt1

			CALL		SetProcessDma & %FFFF

			CALL		ResetRR & %FFFF

			LD		A,34
			LD		(FX & %FFFF),A


;	do multi sector operation

MultIO:			LD		A,(ShellCnt & %FFFF)

MultIO1:		PUSH		AF
			CALL		Cbdos & %FFFF
			OR		A
			JR		NZ,ShellErr

			LD		A,(FX & %FFFF)
			CP		A,33
			CALL		NC,IncrRR & %FFFF

			CALL		AdvDma & %FFFF

			POP		AF
			DEC		A
			JR		NZ,MultIO1

			LD		HL,0000
			RET


;	get disk function for FCB operation

Cbdos:			LD	A,(FX & %FFFF)				;disk function
			LD	C,A


;	master FCB address to BNKBDOS

Cbdos1:			LD	DE,CommonFcb & %FFFF
			CALL	BankBdos & %FFFF

			LD	A,(Aret & %FFFF)
			RET


;	load HL and update counter

ShellErr:		LD	HL,(Aret & %FFFF)
ShellErr2:		LD	A,(ShellCnt & %FFFF)			;new for V2.1
			POP	BC
			SUB	A,B
			ADD	A,A					;*2
			ADD	A,A					;*4
			ADD	A,A					;*8
			ADD	A,A					;*16
			OR	A,H
			LD	H,A
			RET


;	get DMA or FCB and go finish function

ShellRtn:		LD		(Aret & %FFFF),HL
			LD		A,(FX & %FFFF)
			CP		A,33
			CALL		NC,ResetRR & %FFFF

			LD		HL,(HoldDma & %FFFF)		;get saved DMA address
			CALL		SetProcessDma & %FFFF
			JP		BdosE3 & %FFFF


;	test directory buffer with memory

CompareRecs:		LD		DE,(ShellDma & %FFFF)
			LD		HL,DirBuf & %FFFF
			LD		BC,128
			CALL		Compare & %FFFF			;compare buffers

			RET		Z

			POP		HL
			LD		HL,0007
			JR		ShellErr2			;new for V2.1


;	compare two buffers

Compare:		LD		A,(DE)				;HL = 1 buffer, DE = other buffer
			CPI

			INC		DE
			RET		PO				;BD counter = 0000

			JR		Z,Compare

			RET


;	advance DMA address

AdvDma:			LD		HL,(ShellDma & %FFFF)
			LD		DE,128
			ADD		HL,DE
			LD		(ShellDma & %FFFF),HL


;	update DMA address

SetProcessDma:		LD		IX,(ReadyListRoot & %FFFF)
			LD		(IX +PD_DMA),HL
			RET


;	test random record counters

IncrRR:			LD		HL,CommonFcb +33 & %FFFF		;index to random record zero counter
			INC		(HL)
			RET		NZ

			INC		HL
			INC		(HL)
			RET		NZ

			INC		HL
			INC		(HL)
			RET


;	get random counter and do move

ResetRR:		LD		HL,ShellRR & %FFFF
			LD		DE,CommonFcb +33 & %FFFF
			LD		BC,3
			LDIR
			RET


;	chain to program

	external	MemSegTable

Chain:			LD		HL,MemSegTable & %FFFF		;in XDOS System Data Page

			LD		A,(IX+PD_MemSeg)
			ADD		A,A
			ADD		A,A
			LD		E,A
			LD		D,00
			ADD		HL,DE				;index into memory segment table

			LD		D,(HL)				;pick up BASE page address of bank
			LD		E,5Ch				;default file Control Block of base page
			PUSH		DE
			INC		DE				;bump pointer past user # to first letter of file (xxxxx.COM)
			LD		BC,8
			LD		HL,CliPDname & %FFFF

			LDIR						;copy to create file name at base page +5Ch
			SUB		A,A
			LD		(DE),A				;end of string


;	set no user sys stacks

	;		SET		7,(IX +PD_name_2)		;set for no stack swap, IX set from GetMemSeg CALL
			LD		A,(IX +PD_List_Console)

			POP		DE
			PUSH		DE				;recall pointer to base page default FCB 
			LD		(DE),A				;put Con/List there
			LD		E,7Dh				;mask off hight bit and bit 1
			LD		(DE),A

			LD		A,(IX +PD_Drive_User)

			DEC		DE
			LD		(DE),A				;put drive/user code in place
			INC		DE
			INC		DE
			XOR		A,A				;zero A
			LD		(DE),A
			INC		DE

			LD		A,(IX+PD_MemSeg)
			LD		(DE),A


;	assign the Console to the Cli

			LD		C,149				;Assign Console
			POP		DE
			PUSH		DE
			CALL.IL		XdosIX.ADL


;	raise process priority to highest

			LD		C,145				;Set Priority
			LD		E,00
			CALL.IL		Xdos.ADL


;	send special form of Cli command

			LD		C,150				;Send Cli string
			POP		DE
			LD		E,7Ch
			CALL.IL		Xdos.ADL

			LD		C,143				;terminate process
			LD		E,%FF				;code to terminate unconditionally
			JP.LIL		Xdos.ADL			;process will cease to exist

CliPDname:		db	'cli     '


;	Basic Disk Operating System	-Console Portion
;	convert these XIOS calls to direct BDOS calls


	public		Bconst, Bconin, Blist, Bconout			;for XIOS Jump Table in AXIOS.ASM


	IF	UseResBDOSforXIOScons

Bconst:			LD		E,0FEh				;get console status
			LD		C,6				;Function 6 direct console I/O
			JR		CnsFuncIX
	ELSE
			LD		IX,(ReadyListRoot & %FFFF)
Bconst:			LD		A,0Fh
			AND		A,(IX +PD_List_Console)
			LD		D,A
			CALL.IL		ConsoleStatusADL

			RET
	ENDIF


	IF	UseResBDOSforXIOScons

Bconin:			LD		C,3
			JR		CnsFuncIX			;Function 3 Raw Console Input
	ELSE

Bconin:			LD		IX,(ReadyListRoot & %FFFF)
			LD		A,0Fh
			AND		A,(IX +PD_List_Console)
			LD		D,A
			CALL.IL		ConsoleInputADL

			RET
	ENDIF

Blist:			LD		E,C
			LD		C,5
			JR		CnsFuncIX			;can't imagine any app makingdirect XIOS or BIOS calls to use the printer


	IF	UseResBDOSforXIOScons

Bconout:		LD		E,C
			LD		C,4				;Function4 Raw Console Output
	ELSE

Bconout:		LD		IX,(ReadyListRoot & %FFFF)
			LD		A,0Fh
			AND		A,(IX +PD_List_Console)
			LD		D,A
			CALL.IL		ConsoleOutputADL

			RET
	ENDIF


CnsFuncIX:		LD		IX,(ReadyListRoot & %FFFF)

CnsFunc:		LD		HL,FuncTab & %FFFF
			LD		B,00
			ADD		HL,BC
			ADD		HL,BC
			LD		HL,(HL)
			LD		C,E
			LD		B,D				;move passed parameters to BC
			JP		(HL)


;	dispatch table for Console functions

FuncTab:		dw		Reboot
			dw		Func1				;Console Input
			dw		Func2				;Console Output
			dw		Func3				;Raw Console Input
			dw		Func4				;Raw Console Output
			dw		Func5				;List Output
			dw		Func6				;Direct Console I/O
			dw		Func7				;Get I/O Byte
			dw		Func8				;Set I/O Byte
			dw		Func9				;Print String
			dw		Func10				;Read Console Buffer
			dw		Func11				;Get Console Status


;	Bdos console input / return console character with echo

Func1:			CALL		ConEch & %FFFF			;get byte and test
			LD		L,A
			RET


;	Bdos console output / write console character with tab expansion

Func2:			CALL		AttCns & %FFFF
			JP		TabOut & %FFFF


;	raw console input / return raw unattached character

Func3:			CALL		RawAttCns & %FFFF
			JR		DirInp


;	raw console output / write raw unattached console character

Func4:			CALL		RawAttCns & %FFFF
			CALL.IL		ConsoleOutputADL			;XIOS Conout
			RET

;	list output / write list character

Func5:			CALL		TestLstAtt & %FFFF


;	write to list device if already attached

			JP		Z,ListOutput & %FFFF		;XIOS Listout

			PUSH		BC				;must attach list device first
			PUSH		DE
			LD		C,158				;Attach List Device
			CALL.IL		Xdos.ADL

			POP		DE
			POP		BC
			JR		ListOutput


;	direct console I/O		(E register contents appear in C)

;	E =	character	console output
;	E =	FF		read / status (returns immmediately with a character or if none, a 00)
;	E =	FE		status
;	E =	FD		read (suspends if no character available)

Func6:			CALL		RawAttCns & %FFFF
			LD		A,C
			INC		A
			JR		Z,StsDirInp

			INC		A
			JR		Z,StsInp

			INC		A
			JR		Z,DirInp

			CALL.IL		ConsoleOutputADL			;direct to XIOS Conout
ListOutput:		RET


;	get console input or status  -perform the FF function within Function 6

StsDirInp:		PUSH		DE
			CALL		TryStatus & %FFFF

			POP		DE
			OR		A,A
			JR		NZ,DirInp			;go get the character

	if	RespectCPM
			LD		C,142				;Dispatch
			CALL.IL		Xdos.ADL			;this could be a CP/M program that polls for cosole input in an endless loop, hogging the CPU
	endif
			XOR		A,A
			LD		L,A				;indicate that nothing was found
			RET


;	direct console status input

StsInp:			CALL		TryStatus & %FFFF
			LD		L,A
			RET


;	try direct console input

DirInp:			LD		HL,KbChar & %FFFF
	;		CALL		OfstHL & %FFFF
	OffsetHL
			LD		A,(HL)
			LD		(HL),00
			OR		A,A
			CALL.IL		Z,ConsoleInputADL

	;		LD		L,A
			RET


;	print string / write line until $ encountered

Func9:			CALL		AttCns & %FFFF			;BC = string address
		;	CALL		RawAttCns & %FFFF		;

			JP		PrintString & %FFFF		;out to console


;	read console buffer / read a buffered console line

Func10:			CALL		AttCns & %FFFF
		;	CALL		RawAttCns & %FFFF
			JP		Read & %FFFF


;	check console status

Func11:			CALL		TestCnsAtt & %FFFF

			JR		Z,DoConBrk



;	Get or Set I/O Byte / not implemented under MP/M II

Func7:			XOR		A,A
	;		LD		L,A
	;	EI
Func8:			RET


DoConBrk:		CALL		ConBrk & %FFFF
	;		LD		L,A
	;	EI
			RET



;	get process list number / test to determine if list is attached, 0 = detached,

	external	ListAttachTable

TestLstAtt:		DI
			LD		A,(IX +PD_List_Console)

			AND		A,%F0
			RRCA
			RRCA
			RRCA
			RRCA
			PUSH		AF

			LD		HL,ListAttachTable & %FFFF	;in XDOS
			JR		AttCmn


;	get next process link / test to determine if console is attached, 0 = detached

	external	ConAttachTable

TestCnsAtt:		DI
			LD		A,(IX +PD_List_Console)

			AND		A,%0F				;mask for console
			PUSH		AF
			LD		HL,ConAttachTable & %FFFF	;in XDOS

AttCmn:			LD		E,A
			LD		D,00				;Console or List in DE ready as an index factor

			LD		IY,CompCol & %FFFF
			ADD		IY,DE

			ADD		HL,DE
			ADD		HL,DE				;make pointer to process for console

			LEA		DE,IX +PD_Link
			LD		HL,(HL)
			EX		DE,HL
			SBC		HL,DE				;compare
			EX		DE,HL
			JR		Z,TestExt			;if process is the same


;	set next link in process list

			LD		A,(HL)				;get hi pointer to acc
			DEC		HL				;point to low pointer
			OR		A,(HL)				;test for zero
			JR		NZ,TestExt

			LD		(HL),IX				;was 0000, so insert address of our PD into table
			XOR		A,A		;;;;;;;;;;;		;attach ok

TestExt:		EI
			POP		DE				;This is how Console # is moved from A to D
			LD		E,00				;cns required flag false
			RET


;CompCol:		equ		NumOfConsoles * 0			;true if computing column position
;StrtCol:		equ		NumOfConsoles *1			;starting column position after read
;Column:		equ		NumOfConsoles *2			;column position
;KbChar:		equ		NumOfConsoles *3			;initial character = 00
;ListCP:		equ		NumOfConsoles *4			;^P toggle


;	set process as direct console I/O

RawAttCns:		LD		IX,(ReadyListRoot & %FFFF)
			SET		7,(IX +PD_name_0)			;set direct I/O
			SET		7,(IX +PD_name_3)			;set simulated live keyboard
			JR		AttUnAtt


;	set process with Bdos console I/O

AttCns:			LD		IX,(ReadyListRoot & %FFFF)

	;		BIT		7,(IX +PD_name_0)
	;		JR		NZ,AttUnAtt			;added 3 Dec 2024 to test if already set for directI/O



			RES		7,(IX +PD_name_0)			;reset direct I/O
			RES		7,(IX +PD_name_3)			;reset simulated live keyboard


;	attach console if required

AttUnAtt:		CALL		TestCnsAtt & %FFFF
			LD		E,0FFh
			RET		Z				;console required flag true

			PUSH		BC
			PUSH		DE
			PUSH		IY
			LD		C,146				;Attach
			CALL.IL		Xdos.ADL

			POP		IY
			POP		DE
			PUSH		DE				;restore DE
			CALL		DsplyAtchMsg & %FFFF

			POP		DE
			POP		BC
			RET


;	offset HL by console # in D

;OfstHL:		PUSH		DE
;			LD		E,D
;			LD		D,00
;			ADD		HL,DE
;			POP		DE
;			RET


;			console handlers

;	get console status

ConstX:			PUSH		DE
			PUSH		IX
			PUSH		IY

			LD		D,(IX +PD_List_Console)

			CALL.IL		ConsoleStatusADL			;direct from the XIOS Constat

			POP		IY
			POP		IX
			POP		DE
			RET


;	get keyboard data / returns charcter and condition code = NZ if raw input

ConinX:			LD		IX,(ReadyListRoot & %FFFF)
			BIT		7,(IX +PD_name_0)			;test for direct I/O

			LD		D,(IX +PD_List_Console)

			PUSH		DE
			PUSH		AF
			PUSH		IX
			PUSH		IY
			CALL.IL		ConsoleInputADL			;get byte from console direct from XIOS

			POP		IY
			POP		IX
			LD		B,A
			POP		AF				;recover mask result
			LD		A,B
			POP		DE
			RET


;	test pending input / read console character to A, attach console character if

Conin:			CALL		AttCns & %FFFF

			LD		HL,KbChar & %FFFF
	;		CALL		OfstHL & %FFFF
	OffsetHL
			LD		A,(HL)
			LD		(HL),00
			OR		A
			RET		NZ


;	no previous keyboard character ready

			CALL		GetChr & %FFFF			;get character externally and test it

			JR		Conin				;only exit is with keyboard <> 0


;	BDOS console input control test / read character with echo

ConEch:			CALL		Conin & %FFFF

			CALL		EchoC & %FFFF

			RET		C				;echo character

			PUSH		AF
			LD		C,A
			CALL		TabOut & %FFFF

			POP		AF
			RET						;with character in A


;	test control characters / echo character if graphic, 'M' -64, 'J' -64, TAB or BS

EchoC:			CP		A,'M' -64
			RET		Z

			CP		A,'J' -64
			RET		Z

			CP		A,'	'			;tab
			RET		Z

			CP		A,'H' -64
			RET		Z

			CP		A,' '
			RET						;carry set if not graphic


;	set console status / check for character ready

ConBrk:			CALL		ConstX & %FFFF			;get character status directly from the XIOS

			AND		A,01
			PUSH		AF
			LD		HL,KbChar & %FFFF
	;		CALL		OfstHL & %FFFF
	OffsetHL
			POP		AF
			JR		NZ,PgetChr			;jump if character to read in

			LD		A,(HL)
			OR		A,A
			RET		Z				;return if no character in KbChar either

			JP		ConB1 & %FFFF			;active keyboard


;	zero memory at (HL)

PgetChr:		LD		(HL),00				;clear keyboard character to prepare new character


;	character ready, read it, entry used by Conin

GetChr:			CALL		ConinX & %FFFF			;into A
			JP		NZ,ConB0 & %FFFF		;skip character testing if pd name.F0 is on

			CP		'S' -64
			JR		NZ,NotCtS			;check stop screen function


;	found ^S, read next character, dive into console input

GetCtlQ:		CALL		ConinX & %FFFF

			CP		A,'C' -64
			JP		Z,ControlC & %FFFF		;^C implies reboot

			CP		A,'Q' -64
			JR		Z,GotCtlQ

			LD		C,'G' -64
			CALL		ConoutX1 & %FFFF		;send a bell to the console

			JR		GetCtlQ


;	resume output after ^Q

GotCtlQ:		XOR		A
			RET


;	test for ^Q and ^D / not a ^S, not a ^Q ?

NotCtS:			CP		A,'Q' -64
			JR		Z,GotCtlQ			;if so resume output


;	ignore ^Q 's

NotCtQ:			CP		A,'D' -64
			JP		NZ,NotCtD & %FFFF		;if not test for terminate


;	found ^D, detach console, ^D is ignored if in submit in progress

			LD		HL,SystemDataPage +128 & %FFFF
	;		CALL		OfstHL & %FFFF			;submit flag array for this console
	OffsetHL
			LD		A,(HL)				;get flag
			OR		A
			LD		A,00				;set as 0
			RET		NZ				;but not if it was non-0

			PUSH		DE
			LD		HL,ListCP & %FFFF
	;		CALL		OfstHL & %FFFF
	OffsetHL

;	if ^D and ^P, then detach list

			LD		A,(HL)
			OR		A
			JR		Z,NotCtlP

			LD		C,159				;Detach List Device
			CALL.IL		Xdos.ADL


;	detatch - attach Console

NotCtlP:		LD		C,147				;Detach Console
			CALL.IL		Xdos.ADL


;	then attach console back unless console not required

			POP		DE
			LD		A,E
			OR		A,A
			RET		Z				;return now if console not required

			PUSH		DE
			LD		C,146				;Attach Console
			CALL.IL		Xdos.ADL

			POP		DE


;	show attached process / print console attach message

DsplyAtchMsg:		LD		BC,AtchMsg & %FFFF
			CALL		Xprint & %FFFF

			LD		HL,(ReadyListRoot & %FFFF)


;	print process name & 'M' -64,'J' -64 on console

	public		DsplyNm	

DsplyNm:		CALL		PdsplyNm & %FFFF


;	output 'M' -64,'J' -64 without ConBrk calls

XcrLF:			LD		C,'M' -64
			CALL		ConoutX1 & %FFFF

			LD		C,'J' -64
			CALL		ConoutX1 & %FFFF

			XOR		A,A
			RET


;	get next process and cr,lf	-used by BNKBDOS only

	public		GetProcessCRlf

GetProcessCRlf:		LD		IX,(ReadyListRoot & %FFFF)
			CALL		TestCnsAtt & %FFFF

			JR		Z,XcrLF

			RET


;	try console status


TryStatus:		LD		HL,KbChar & %FFFF
	;		CALL		OfstHL & %FFFF
	OffsetHL
			LD		A,(HL)
			OR		A,A
			RET		NZ

			LD		A,0Fh
			AND		A,(IX +PD_List_Console)
			LD		D,A
			CALL.IL		ConsoleStatusADL

			RET


;	print process name

PdsplyNm:		LD		BC,PD_name_0
			ADD		HL,BC
			LD		E,8

DspLoop:		LD		C,(HL)
			PUSH		HL				;pointer
			CALL		ConoutX & %FFFF	

			POP		HL
			INC		HL
			DEC		E
			JR		NZ,DspLoop

			INC		E				;console required set true
			RET


;	check for process terminate / not a ^D, ^C ?

NotCtD:			CP		'C' -64
			JR		NZ,ConB0


;	preset for process abort

ControlC:		LD		HL,SystemDataPage +128 & %FFFF	;submit flag array
	;		CALL		OfstHL & %FFFF
	OffsetHL
			LD		A,(HL)
			OR		A,A
			JR		Z,CtlCnt

			PUSH		HL
			LD		BC,SubMsg & %FFFF
			CALL		Query & %FFFF			;print message and  solicit an answer

			POP		HL
			JR		NZ,CtlCnt

			LD		(HL),00


;	test for supress abort flag

CtlCnt:			LD		IX,(ReadyListRoot & %FFFF)
			BIT		7,(IX +PD_name_7)			;test if abort-proof
			JR		Z,NotCtlCsupr			;if not show abort

			SET		7,(IX +PD_name_6)			;indicate that an attempt was made
			XOR		A,A				;zero for fail
			RET


;	show abort process and get keyboard / test to see if this is a user process

NotCtlCsupr:		LD		A,(IX+PD_MemSeg)
			OR		A,A
			RET		Z

			INC		A
			RET		Z				;ignore ^C if system process running

			LD		BC,AbtMsg1 & %FFFF
			CALL		Xprint & %FFFF			;print 'Abort (Y/N) ?'

			LD		HL,(ReadyListRoot & %FFFF)
			CALL		PdsplyNm & %FFFF

			LD		BC,AbtMsg2 & %FFFF
			CALL		Query & %FFFF

			LD		IX,(ReadyListRoot & %FFFF)
			JP		Z,Reboot & %FFFF

			XOR		A,A
			RET


;	get byte from RAM / character in A, save it

ConB0:			LD		HL,KbChar & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			LD		(HL),A


;	set accumulator to 1 / return with A = true

ConB1			LD		A,01
			RET


;	print message and get answer

Query:			CALL		Xprint & %FFFF

EatCtlC			CALL		ConinX & %FFFF

			AND		7Fh
			CP		'C' -64
			JR		Z,EatCtlC

			PUSH		AF				;save answer
			LD		C,A
			CALL		ConoutX1 & %FFFF		;print it

			LD		C,'M' -64
			CALL		ConoutX1 & %FFFF

			LD		C,'J' -64			;do a line feed
			CALL		ConoutX1 & %FFFF

			POP		AF				;recover answer
			AND		5Fh				;force upper case
			CP		A,'Y'				;test if yes	
			RET


;	test I/O for k.b. or console and get/send byte
;	compute character position / write console character from C
;	CompCol = true if computing column position

		if	 ExpandTabSupp = False
TabOut:						;it is safe to put tabs on the screen
		endif

Conout:			LD		HL,CompCol & %FFFF

	;		CALL		OfstHL & %FFFF
	OffsetHL
			LD		A,(HL)
			OR		A,A
			JR		NZ,CompOut


;	write the character, then compute the column, write character from C

			PUSH		BC
			CALL		ConoutX & %FFFF			;externally, to console


;	get live keyboard simulation flag / test for simulated 'live keyboard', PD Name(3) = off

			LD		IX,(ReadyListRoot & %FFFF)
			BIT		7,(IX +PD_name_3)			;ConBrk only if simulated live keyboard
			CALL		Z,ConBrk & %FFFF			;check for screen stop function

			POP		BC
			PUSH		BC
			PUSH		DE				;recall and save character and console # and compute column


;	may be copying to the list device

			LD		HL,ListCP & %FFFF
	;		CALL		OfstHL & %FFFF
	OffsetHL
			BIT		0,(HL)
			CALL		NZ,Func5 & %FFFF			;echo to printer if needed

			POP		DE
			POP		BC				;recall the character and console #

CompOut:		LD		A,C				;recall the character and compute the column position
			LD		HL,Column & %FFFF
	;		CALL		OfstHL & %FFFF			;A = character, HL= .column
	PUSH	AF
	OffsetHL
	POP	AF
			CP		A,'~' +1
			RET		Z				;no column change if nulls

			INC		(HL)				;column = column+1
			CP		A,' '
			RET		NC				;return if graphic


;	not graphic, reset column position

			DEC		(HL)				;column = column-1
			LD		A,(HL)
			OR		A,A
			RET		Z				;return if at 0


;	not at zero, may be backspace or end of line

			LD		A,C
			CP		A,'H' -64
			JR		NZ,NotBackSp

			DEC		(HL)				;column = column-1
			RET


;	not a backspace, end of line ?

NotBackSp:		CP		A,'J' -64
			RET		NZ				;return if not

			LD		(HL),0				;end of line, column = 0
			RET


;	print controls on screen / send character in C with possible preceding up arrow

CtlOut:			LD		A,C
			CALL		EchoC & %FFFF			;CY if not graphic (or special case)

			JP		NC,TabOut & %FFFF			;skip if graphic, TAB, 'M' -64, 'J' -64, or backspace


;	send the preceding up arrow ^

			PUSH		AF
			LD		C,'^'
			CALL		Conout & %FFFF

			POP		AF
			ADD		'A' -1				;convert it to a printable letter
			LD		C,A				;drop through and print


		if	ExpandTabSupp

;	test for tab character / expand tabs to the console

TabOut:			LD		A,C
			CP		A,'	'			;tab
			JR		NZ,Conout			;direct to Conout if not


;	print 8 spaces for a TAB / TAB encountered, move to the next TAB postion

Tab0:			LD		C,' '
			CALL		Conout & %FFFF			;another blank

			CALL		LdaColumn & %FFFF

			AND		A,07				;is column mod 8 = 0 ?, an even column multiple of 8 ?
			JR		NZ,Tab0				;back for another if not

			RET
		endif

;	backup one screen position

Backup:			CALL		PctlH & %FFFF

			LD		C,' '
			CALL		ConoutX1 & %FFFF


;	send backspace to console without affecting column count

PctlH:			LD		C,'H' -64


;	print on XIOS console

	public		ConoutX

ConoutX:		RES		7,C				;here is where the high bit is masked
ConoutX1:		PUSH		DE

	LD	D,(IX +PD_List_Console)

			CALL.IL		ConsoleOutputADL		;pass it off to the XIOS Conout

			POP		DE
			RET


;	print #, 'M' -64, 'J' -64, for ^X, ^U, ^R functions, then move

CRlfP:			LD		C,'#'
			CALL		Conout & %FFFF
			CALL		CRlf & %FFFF


;	column = 0, move to StrtCol

CRlfP0:			CALL		LdaColumn & %FFFF

			LD		HL,StrtCol & %FFFF
	;		CALL		OfstHL & %FFFF
	PUSH	AF
	OffsetHL
	POP	AF
			CP		(HL)
			RET		NC				;stop when column reaches starting column

			LD		C,' '
			CALL		Conout & %FFFF			;print a blank

			JR		CRlfP0


;	print 'M' -64,'J' -64

CRlf:			LD		C,'M' -64
			CALL		Conout & %FFFF

			LD		C,'J' -64
			JP		Conout & %FFFF


;	get process and message

	public		GetProcessMsg		;used only by BANKBDOS

GetProcessMsg:		LD		IX,(ReadyListRoot & %FFFF)
			PUSH		BC
			CALL		TestCnsAtt & %FFFF

			POP		BC
			RET		NZ


;	print message to null / print routine which does not ConBrk, BC = string addr

Xprint:			LD		A,(BC)
			OR		A,A
			RET		Z

			PUSH		BC
			LD		C,A
			CALL		ConoutX1 & %FFFF

			POP		BC
			INC		BC
			JR		Xprint


;	print message until (BC) = '$'

PrintString:		LD		A,(BC)				;get byte
			CP.S		A,(IX +PD_String_Delimeter)
			INC		BC				;else point next: BC stays intact all the way to the app calling the Print String function
			RET		Z				;if so return

			PUSH		BC				;and save pointer
			LD		C,A				;into C for print
			CALL		TabOut & %FFFF			;go print with tab expansion

			POP		BC				;recover pointer
			JR		PrintString

	
;	re-enter console input buffer routine / entry to read, restores buffer addres

Pread:			POP		BC


;	get console input buffer / BC = address, maximum length, current length, buff

Read:			PUSH		BC				;save buffer address for possible ^X or ^H
			CALL		LdaColumn & %FFFF

			LD		HL,StrtCol & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			LD		(HL),A				;save start for ^X or ^H

			LD		H,B
			LD		L,C
			LD		C,(HL)
			INC		HL
			PUSH		HL
			LD		B,00


;	B  = curent buffer length
;	C  = maximum buffer length
;	HL = next to fill -1

ReadNx:			PUSH		BC				;read next character, HL, BC active
			PUSH		HL				;buffer length, maxchars, HL saved

ReadN0			CALL		Conin & %FFFF

			AND		A,7Fh				;next character in A
			POP		HL
			POP		BC				;reactivate counters
			CP		A,'M' -64
			JP		Z,ReadEn & %FFFF		;end of line ?

			CP		A,'J' -64
			JP		Z,ReadEn & %FFFF		;also end of line

			CP		A,'H' -64
			JR		NZ,NotH				;backspace ?


;	are there any characters to back over?

BackOver:		LD		A,B				;new entry point for V2.1
			OR		A,A
			JR		Z,ReadNx


;	chracters remain in buffer, backup one

			DEC		B				;remove one character
			CALL		LdaColumn & %FFFF

			LD		HL,CompCol & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			LD		(HL),A				;CompCol > 0 marks repeat as length compute
			JR		LineLen				;uses same code as repeat


;	test for rubout character / not a backspace

NotH			CP		A,'~' +1
			JR		Z,BackOver			;rubout character?


;	test for control P, not end of line, list toggle ?

NotE:			CP		A,'P' -64
			JR		NZ,NotP				;skip if not ^P

			LD		A,(KBproc & %FFFF)
			OR		A,A
			JR		NZ,NotP


;	list toggle change parity

			PUSH		HL				;save next to fill -1
			PUSH		BC
			PUSH		DE
			LD		HL,ListCP & %FFFF
	;		CALL		OfstHL & %FFFF			;HL = list ^P flag
	OffsetHL
			LD		A,01
			XOR		A,(HL)
			LD		(HL),A				;listCP = ListCP
			PUSH		HL				;save address of ListCP
			JR		NZ,PrntrOn			;if printer to be turned on

PrntrOff:		LD		(HL),00				;zero ListCP (console)
			LD		C,159				;Detach List Device
			CALL.IL		Xdos.ADL			;give back MXList

			POP		HL
			JR		CtlPxit


;	test printer available

PrntrOn:		CALL		TestLstAtt & %FFFF

			POP		HL
			JR		Z,CtlPxit


;	printer is busy, cannot do ^P

			LD		(HL),00
			LD		BC,PbsyMsg & %FFFF
			POP		DE
			PUSH		DE
			CALL		Xprint & %FFFF

;			JR		PrntrOnQuiet

CtlPxit:
;			LD		C,'G' -64
;			CALL		ConoutX1			;Xios Conout


PrntrOnQuiet:		POP		DE
			POP		BC
			POP		HL
			JR		ReadNx				;for another character


;	test for ^X 	/ not a ^P, line delete ?

NotP:			CP		A,'X' -64
			JR		NZ,NotX

			POP		HL				;discard start position, loop while column > StrtCol

BackX			LD		HL,StrtCol & %FFFF
	;		CALL		OfstHL & %FFFF
	OffsetHL
			LD		A,(HL)
			LD		HL,Column & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			CP		(HL)
			JP		NC,Pread & %FFFF			;start again

			DEC		(HL)				;column = column-1
			CALL		Backup & %FFFF			;just one position

			JR		BackX


;	test for ^U	/ not a ^X, ^U ?

NotX:			CP		A,'U' -64
			JR		NZ,NotU

			CALL		CRlfP & %FFFF			;physical EOL

			POP		HL				;discard starting position
			JP		Pread & %FFFF			;to start all over


;	test for ^R	/ not a line delete, repeat line?

NotU:			CP		A,'R' -64
			JR		NZ,NotR


;	repeat line , or compute line length if CompCol > 0

LineLen:		PUSH		BC
			CALL		CRlfP & %FFFF			;save line length

			POP		BC
			POP		HL
			PUSH		HL
			PUSH		BC				;current buffer, max chars, HL = beginning buffer

Rep0:			LD		A,B
			OR		A
			JR		Z,Rep1				;count length to 0

			INC		HL
			LD		C,(HL)				;next to print
			DEC		B
			PUSH		BC
			PUSH		HL				;count length down
			CALL		CtlOut & %FFFF			;character echoed

			POP		HL
			POP		BC
			JR		Rep0				;recall the remaining count and go for the next character


;	check for editing done	/ end of repeat, recall lengths, original BC still rem

Rep1:			PUSH		HL				;save to next fill
			LD		HL,CompCol & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			LD		A,(HL)
			OR		A,A				;>0 if computing length
			JP		Z,ReadN0 & %FFFF		;for another character if so


;	column position computed for ^H

			LD		HL,Column & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			SUB		A,(HL)				;diff > 0
			LD		HL,CompCol & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			LD		(HL),A				;count down below
	

;	move back CompCol -Column spaces

BackSp:			CALL		Backup & %FFFF			;move back one more space

			LD		HL,CompCol & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			DEC		(HL)
			JR		NZ,BackSp

			JP		ReadN0 & %FFFF			;for next character


;	update input buffer	/ not a ^R, place into buffer

NotR:			INC		HL
			LD		(HL),A				;character moved to memory
			INC		B				;decrement buffer length


;	look for random control character

RdEch1:			PUSH		BC
			PUSH		HL				;active values saved
			LD		C,A
			CALL		CtlOut & %FFFF			;could even be ^C

			POP		HL
			POP		BC
			LD		A,B				;move the length to A
			CP		A,C
			JP		C,ReadNx & %FFFF		;go for another if not


;	set end of line		/ end of read operation, store buffer length

ReadEn:			POP		HL
			LD		(HL),B				;current length
			POP		HL				;discard buffer address
			LD		C,'M' -64
			JP		Conout & %FFFF			;return the cursor to the beginning of the line


;	get I/O index table 2

LdaColumn:		LD		HL,Column & %FFFF
	;		CALL		OfstHL & %FFFF
		PUSH	AF
		OffsetHL
		POP	AF
			LD		A,(HL)
			RET



;	debugger breakpoint entry 

BrkVctr			equ		48				;System Data Page Offset

	public		BrkPt

BrkPt:			DI
			PUSH		HL
			PUSH		AF
			LD		IX,(ReadyListRoot & %FFFF)	;get process memory table index
			LD		A,(IX +PD_MemSeg)
			ADD		A,A
			ADD		A,BrkVctr			;break point vector table idx
			LD		L,A				;set L to correct vector, HL = breakpoint handler address
			LD		H,high SystemDataPage

;			LD		A,(HL)

;			INC		HL
;			LD		H,(HL)
;			LD		L,A

;			PUSH		HL
;			POP		IX

			LD		IX,(HL)

			POP		AF
			POP		HL
			JP		(IX)

;PrioritySave:		ds	1

;		disk and list data structures

;	disk mutual exclusion circular queue control block

DiskCqcb:		dw		0000				;link
			db		'MXDisk  '			;name
			dw		0000				;message length
			dw		0001				;number of messages
			dw		0000				;dq process head
			dw		0000				;nq process head
			dw		0000				;message in
			dw		0000				;message out
			dw		0000				;message count
			dw		0000				;owner process descriptor address
MXDisk:			dw		DiskCqcb			;name


;	list mutual exclusion circular queue control block

ListCqcb:		dw		0000				;link
			db		'MXList  '			;name
			dw		0000				;message length
ListNmsgs:		dw		0FFFFh				;number of messages
			dw		0000				;dq process head
			dw		0000				;nq process head
			dw		0000				;message in
			dw		0000				;message out
ListMsgCnt:		dw		0FFFFh				;message count
			dw		ListCqcb -4			;owner process descriptor address


;	vectors for record I/O functions

	public		UserMemSeg,CommonDma,ListCP

MultFxs:		db		20,21,33,34,40			;read seq, write seq, read rand, write rand, write rand 0

ShellCnt:		db		00
FX:			db		00
ShellRR:		db		00,00,00
HoldDma:		dw24		0000
ShellDma:		dw24		0000

PbsyMsg:		db		'M' -64,'J' -64,'Printer Busy','M' -64,'J' -64,00,'$'
AbtMsg1:		db		'M' -64,'J' -64,'Abort ',00,'$'
AbtMsg2:		db		' (Y/N) ?',00,'$'
AtchMsg:		db		'M' -64,'J' -64,'Attach:  ',00,'$'
SubMsg:			db		'M' -64,'J' -64,'Terminate Submit ?',00,'$'

KBproc:			db		00				;KB process resident flag
DmaBufA:		ds		2				;DMA buffer address (current active one)
UserMemSeg:		ds		1				;saved user memory segment index
Aret:			ds		2				;address value to return

CompCol:		blkb		NumOfConsoles,00		;true if computing column position
StrtCol:		blkb		NumOfConsoles,00		;starting column position after read
Column:			blkb		NumOfConsoles,00		;column position
KbChar:			blkb		NumOfConsoles,00		;initial character = 00
ListCP:			blkb		NumOfConsoles,00		;^P toggle

EntSP:			ds		2
CommonDma:		blkb		20,00				;16,00 Common Bank storage for working FCB

CommonFcb:		ds		36				;must appear no closer 16b from CommonDma

			ds		128
BnkBdosStack: