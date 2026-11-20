; Disjoint journal buffers. No window.

JBEFORE   EQU   $5000
JAFTER    EQU   $5200
JPACK     EQU   $5400
JHEAD     EQU   $5600
JMARK     EQU   $5800
JHCRC     EQU   JHEAD+508
JPCRC     EQU   JPACK+508
JMCRC     EQU   JMARK+508

