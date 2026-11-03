	ORG	100H
	LD	DE,MSG		; The greeting.
	LD	C,9		; Print to the $.
	CALL	5
	RET
%INCLUDE "MSG.ASM"
