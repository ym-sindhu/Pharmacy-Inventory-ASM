INCLUDE pharmacy.inc

; shared data defined (PUBLIC) in inventory.asm
EXTERN medList:BYTE, medCount:DWORD, nextId:DWORD

.data
dataFileName BYTE "medicines.dat", 0
fileMagic    DWORD 50484D31h        ; "PHM1" file signature
fileHandle   DWORD ?
bytesDone    DWORD ?
dataBytes    DWORD ?
checksumVal  DWORD ?
readMagic    DWORD ?
readCount    DWORD ?
readNextId   DWORD ?
readChecksum DWORD ?

.code
;---------------------------------------------------------------------
; SaveInventory
; Writes the whole inventory to medicines.dat.
; Receives: nothing
; Returns:  EAX = 1 on success, 0 on failure
;---------------------------------------------------------------------
SaveInventory PROC USES ebx ecx edx
    INVOKE CreateFile, ADDR dataFileName, GENERIC_WRITE, DO_NOT_SHARE,
           0, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0
    cmp  eax, INVALID_HANDLE_VALUE
    je   save_failed
    mov  fileHandle, eax

    ; size of the record block = count * SIZEOF Medicine
    mov  eax, medCount
    mov  ebx, SIZEOF Medicine
    mul  ebx
    mov  dataBytes, eax
    INVOKE ComputeChecksum, ADDR medList, dataBytes
    mov  checksumVal, eax

    INVOKE WriteFile, fileHandle, ADDR fileMagic, 4, ADDR bytesDone, 0
    INVOKE WriteFile, fileHandle, ADDR medCount, 4, ADDR bytesDone, 0
    INVOKE WriteFile, fileHandle, ADDR nextId, 4, ADDR bytesDone, 0
    INVOKE WriteFile, fileHandle, ADDR medList, dataBytes, ADDR bytesDone, 0
    INVOKE WriteFile, fileHandle, ADDR checksumVal, 4, ADDR bytesDone, 0
    mov  ebx, eax                   ; result of the last write
    INVOKE CloseHandle, fileHandle
    cmp  ebx, 0
    je   save_failed
    mov  eax, 1
    ret
save_failed:
    mov  eax, 0
    ret
SaveInventory ENDP

;---------------------------------------------------------------------
; LoadInventory
; Reads medicines.dat into memory and checks it.
; Receives: nothing
; Returns:  EAX = 1 loaded, 0 file not found, 2 file damaged
;---------------------------------------------------------------------
LoadInventory PROC USES ebx ecx edx
    INVOKE CreateFile, ADDR dataFileName, GENERIC_READ, DO_NOT_SHARE,
           0, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0
    cmp  eax, INVALID_HANDLE_VALUE
    jne  file_opened
    mov  eax, 0                     ; first run: no file yet
    ret
file_opened:
    mov  fileHandle, eax

    ; ---- header ----
    INVOKE ReadFile, fileHandle, ADDR readMagic, 4, ADDR bytesDone, 0
    mov  eax, readMagic
    cmp  eax, fileMagic
    jne  load_damaged
    INVOKE ReadFile, fileHandle, ADDR readCount, 4, ADDR bytesDone, 0
    INVOKE ReadFile, fileHandle, ADDR readNextId, 4, ADDR bytesDone, 0
    mov  eax, readCount
    cmp  eax, MAX_MEDS
    jg   load_damaged               ; impossible count
    cmp  eax, 0
    jl   load_damaged

    ; ---- records ----
    mov  ebx, SIZEOF Medicine
    mul  ebx
    mov  dataBytes, eax
    INVOKE ReadFile, fileHandle, ADDR medList, dataBytes, ADDR bytesDone, 0
    mov  eax, bytesDone
    cmp  eax, dataBytes
    jne  load_damaged

    ; ---- checksum ----
    INVOKE ReadFile, fileHandle, ADDR readChecksum, 4, ADDR bytesDone, 0
    INVOKE ComputeChecksum, ADDR medList, dataBytes
    cmp  eax, readChecksum
    jne  load_damaged

    INVOKE CloseHandle, fileHandle
    mov  eax, readCount
    mov  medCount, eax
    mov  eax, readNextId
    mov  nextId, eax
    INVOKE RefreshAllFlags
    mov  eax, 1
    ret

load_damaged:
    INVOKE CloseHandle, fileHandle
    mov  medCount, 0                ; start with an empty inventory
    mov  nextId, 101
    mov  eax, 2
    ret
LoadInventory ENDP

;---------------------------------------------------------------------
; SaveFromMenu
; Menu option 11: saves and shows the result.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
SaveFromMenu PROC USES eax
    mColor lightGreen
    mPrintLn "  ===================== SAVE TO FILE ====================="
    mColor white
    INVOKE SaveInventory
    cmp  eax, 1
    jne  save_error
    mColor lightGreen
    mPrint "  "
    mov  eax, medCount
    call WriteDec
    mPrintLn " record(s) saved to medicines.dat"
    mColor white
    ret
save_error:
    mColor lightRed
    mPrintLn "  Error: the file could not be saved."
    mColor white
    ret
SaveFromMenu ENDP

END
