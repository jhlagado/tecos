; Entry jump precedes the
; ordered editor modules.

  ORG CODEBASE

; EditorTransientStart

traSta:

  jp entry

; Patchable configuration at $0103: tag,
; layout version, columns, rows and
; flags. The probe flag selects the
; TEC-OS console geometry when present.
; EditorConfig

Config:   DB    "ECFG",1

; EditorConfigColumns

CfgCol:   DB    80

; EditorConfigRows

CfgRow:   DB    24

; EditorConfigFlags

CfgFla:   DB    CFGPRO

; EditorCodeStart

codSta:
