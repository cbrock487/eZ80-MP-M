		title	"XDC	-- XIOS disk configuration tables"

	nolist
	include		OSequates.inc
	list

;	These are the XIOS Index register accessed Disk Variables. Looked up when SelectDisk is CALLed.


	segment		System_Bank

	.assume		ADL = 1

	public		XDVa

XDVa:		dw24		DPHa
		dw24		-1					;CurrentReadSector
		dw24		-1					;CurrentWriteSector
		dw24		FlashBuffBase				;ReadBuffer location
		dw24		FlashBuffBase +(1 *FlashBuffSize)	;WriteBuffer location
		dw24		DriveSize *0
		db		00					;WrBufActive
		db		%FF					;WrBufTimer FF=inactive

XDVb:		dw24		DPHb
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(2 *FlashBuffSize)
		dw24		FlashBuffBase +(3 *FlashBuffSize)
		dw24		DriveSize *1
		db		00
		db		%FF

XDVc:		dw24		DPHc
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(4 *FlashBuffSize)
		dw24		FlashBuffBase +(5 *FlashBuffSize)
		dw24		DriveSize *2
		db		00
		db		%FF


XDVd:		dw24		DPHd
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(6 *FlashBuffSize)
		dw24		FlashBuffBase +(7 *FlashBuffSize)
		dw24		DriveSize *3
		db		00
		db		%FF

XDVe:		dw24		DPHe
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(8 *FlashBuffSize)
		dw24		FlashBuffBase +(9 *FlashBuffSize)
		dw24		DriveSize *4
		db		00
		db		%FF

XDVf:		dw24		DPHf
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(10 *FlashBuffSize)
		dw24		FlashBuffBase +(11 *FlashBuffSize)
		dw24		DriveSize *5
		db		00
		db		%FF

XDVg:		dw24		DPHg
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(12 *FlashBuffSize)
		dw24		FlashBuffBase +(13 *FlashBuffSize)
		dw24		DriveSize *6
		db		00
		db		%FF

XDVh:		dw24		DPHh
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(14 *FlashBuffSize)
		dw24		FlashBuffBase +(15 *FlashBuffSize)
		dw24		DriveSize *7
		db		00
		db		%FF

XDVi:		dw24		DPHi
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(16 *FlashBuffSize)
		dw24		FlashBuffBase +(17 *FlashBuffSize)
		dw24		DriveSize *8
		db		00
		db		%FF

XDVj:		dw24		DPHj
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(18 *FlashBuffSize)
		dw24		FlashBuffBase +(19 *FlashBuffSize)
		dw24		DriveSize *9
		db		00
		db		%FF

XDVk:		dw24		DPHk
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(20 *FlashBuffSize)
		dw24		FlashBuffBase +(21 *FlashBuffSize)
		dw24		DriveSize *10
		db		00
		db		%FF

XDVl:		dw24		DPHl
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(22 *FlashBuffSize)
		dw24		FlashBuffBase +(23 *FlashBuffSize)
		dw24		DriveSize *11
		db		00
		db		%FF

XDVm:		dw24		DPHm
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(24 *FlashBuffSize)
		dw24		FlashBuffBase +(25 *FlashBuffSize)
		dw24		DriveSize *12
		db		00
		db		%FF

XDVn:		dw24		DPHn
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(26 *FlashBuffSize)
		dw24		FlashBuffBase +(27 *FlashBuffSize)
		dw24		DriveSize *13
		db		00
		db		%FF

XDVo:		dw24		DPHo
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(28 *FlashBuffSize)
		dw24		FlashBuffBase +(29 *FlashBuffSize)
		dw24		DriveSize *14
		db		00
		db		%FF

XDVp:		dw24		DPHp
		dw24		-1
		dw24		-1
		dw24		FlashBuffBase +(30 *FlashBuffSize)
		dw24		FlashBuffBase +(31 *FlashBuffSize)
		dw24		DriveSize *15
		db		00
		db		%FF


;	BNKBDOS uses these buffers called Allocation Vectors. These have to be referenced in Z80 mode.

	.assume		ADL = 0

ALVa:		ds		1024
ALVb:		ds		1024
ALVc:		ds		1024
ALVd:		ds		1024
ALVe:		ds		1024
ALVf:		ds		1024
ALVg:		ds		1024
ALVh:		ds		1024
ALVi:		ds		1024
ALVj:		ds		1024
ALVk:		ds		1024
ALVl:		ds		1024
ALVm:		ds		1024
ALVn:		ds		1024
ALVo:		ds		1024
ALVp:		ds		1024



;	These are in Common memory and care must be taken to make sure they are always refenced in Z80 mode.

	segment		Common_Bank

DPHa:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVa

DPHb:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVb

DPHc:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVc

DPHd:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVd

DPHe:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVe

DPHf:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVf

DPHg:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVg

DPHh:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVh

DPHi:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVi

DPHj:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVj

DPHk:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVk

DPHl:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVl

DPHm:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVm

DPHn:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVn

DPHo:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVo

DPHp:		dw		0000		;XLT
		ds		6		;scratch for BNKBDOS
		dw		DirBuf
		dw		DPBhd
		dw		0000
		dw		ALVp


;	make one DPB for all logical hard disk drives		;in common memory

DPBhd:		dw		%FFF8		;SPT
		db		06		;BSH
		db		%3F		;BLM
		db		03		;EXM
		dw		%1FFE		;DSM
		dw		%0FFF		;DRM
		db		%FF		;AL0
		db		%FF		;AL1
		dw		%8000		;CKS
		dw		0000		;OFF

	public		DirBuf
DirBuf.24	ds	1
DirBuf:		ds	128


