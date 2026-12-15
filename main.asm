;=====================================================================
;            PHARMACY MEDICINE INVENTORY SYSTEM
; Members    : Yasir Moeez (01-134242-137)  |  Taha Irfan (01-134242-151)
; GitHub     : https://github.com/ym-sindhu/Pharmacy-Inventory-ASM
; Login      : username = admin    password = pharma123
;=====================================================================
INCLUDE pharmacy.inc

; shared data defined (PUBLIC) in inventory.asm
EXTERN medCount:DWORD, billCount:DWORD, sessionSales:REAL8

.data
;-------- login (password stored XOR-encrypted, never in plain text) --
storedUser  BYTE "admin", 0
storedPass  BYTE 'p' XOR PASS_KEY, 'h' XOR PASS_KEY, 'a' XOR PASS_KEY
            BYTE 'r' XOR PASS_KEY, 'm' XOR PASS_KEY, 'a' XOR PASS_KEY
            BYTE '1' XOR PASS_KEY, '2' XOR PASS_KEY, '3' XOR PASS_KEY, 0
userBuf     BYTE 32 DUP(0)
passBuf     BYTE 32 DUP(0)

MENU_ITEMS  = 11                    ; highest menu option number

startTicks  DWORD ?
blinkOn     DWORD 0
blinkCount  DWORD 0
dateNow     SYSTEMTIME <>

.code

DrawBox PROC USES eax ecx, leftX:DWORD, topY:DWORD, boxWidth:DWORD, boxHeight:DWORD
    LOCAL curRow:DWORD
    ; top line
    INVOKE MoveCursor, leftX, topY
    mov  al, 201                    ; top-left corner
    call WriteChar
    mov  ecx, boxWidth
    sub  ecx, 2
    mov  al, 205                    ; horizontal line
top_line:
    call WriteChar
    loop top_line
    mov  al, 187
    call WriteChar
    ; sides
    mov  eax, topY
    inc  eax
    mov  curRow, eax
    mov  ecx, boxHeight
    sub  ecx, 2
side_lines:
    INVOKE MoveCursor, leftX, curRow
    mov  al, 186
    call WriteChar
    mov  eax, leftX
    add  eax, boxWidth
    dec  eax
    INVOKE MoveCursor, eax, curRow
    mov  al, 186
    call WriteChar
    inc  curRow
    loop side_lines
    ; bottom line
    INVOKE MoveCursor, leftX, curRow
    mov  al, 200
    call WriteChar
    mov  ecx, boxWidth
    sub  ecx, 2
    mov  al, 205
bottom_line:
    call WriteChar
    loop bottom_line
    mov  al, 188
    call WriteChar
    ret
DrawBox ENDP

ShowSplash PROC USES eax ecx edx
    call Clrscr
    mColor lightCyan
    INVOKE DrawBox, 10, 2, 60, 9
    mColor white
    INVOKE MoveCursor, 20, 4
    mPrint "PHARMACY MEDICINE INVENTORY SYSTEM"
    INVOKE MoveCursor, 21, 6
    mPrint "x86 Assembly  |  MASM + Irvine32"
    INVOKE MoveCursor, 24, 8
    mPrint "CEL324 COAL Lab Project"

    ; loading bar
    INVOKE MoveCursor, 20, 12
    mPrint "Loading "
    mColor lightGreen
    mov  ecx, 30
bar_loop:
    mov  al, 219                    ; solid block
    call WriteChar
    mov  eax, 30
    call Delay
    loop bar_loop
    mColor white

    ; wait for a key, blink the message, ESC quits
    ; (a memory counter is used because API calls change ECX)
    mov  blinkCount, 0
wait_loop:
    INVOKE GetAsyncKeyState, VK_ESCAPE
    test ax, 8000h                  ; high bit = key is down
    jnz  splash_quit
    call ReadKey                    ; ZF = 1 if no key waiting
    jz   no_key
    cmp  al, 27                     ; ESC read from the buffer
    je   splash_quit
    jmp  splash_go
no_key:
    inc  blinkCount
    test blinkCount, 7              ; every 8 turns ...
    jnz  no_toggle
    xor  blinkOn, 1                 ; ... toggle the message
    INVOKE MoveCursor, 18, 15
    cmp  blinkOn, 0
    je   hide_msg
    mColor yellow
    mPrint "Press any key to continue  (ESC = quit)"
    mColor white
    jmp  no_toggle
hide_msg:
    INVOKE PrintSpaces, 40
no_toggle:
    mov  eax, 60
    call Delay
    jmp  wait_loop

splash_go:
    mov  eax, 1
    ret
splash_quit:
    mov  eax, 0
    ret
ShowSplash ENDP

;---------------------------------------------------------------------
; Login
; Asks for username and password, MAX_TRIES attempts.
; The typed password is XOR-encrypted and compared with REPE CMPSB.
; Receives: nothing
; Returns:  EAX = 1 if login succeeded, 0 otherwise
;---------------------------------------------------------------------
Login PROC USES ebx ecx esi edi
IF SKIP_LOGIN                       ; conditional assembly
    mov  eax, 1
    ret
ELSE
    mov  ebx, MAX_TRIES
try_login:
    call Clrscr
    mColor lightCyan
    INVOKE DrawBox, 20, 3, 40, 3
    INVOKE MoveCursor, 32, 4
    mPrint "STAFF LOGIN"
    mColor white
    INVOKE MoveCursor, 22, 8
    mPrint "Username : "
    mov  edx, OFFSET userBuf
    mov  ecx, SIZEOF userBuf
    call ReadString
    INVOKE MoveCursor, 22, 10
    mPrint "Password : "
    INVOKE ReadPassword, ADDR passBuf, SIZEOF passBuf - 1

    ; encrypt what was typed: XOR every character with the key
    mov  esi, OFFSET passBuf
encrypt_loop:
    mov  al, [esi]
    cmp  al, 0
    je   encrypt_done
    xor  al, PASS_KEY
    mov  [esi], al
    inc  esi
    jmp  encrypt_loop
encrypt_done:

    ; compare username
    INVOKE StrEqual, ADDR userBuf, ADDR storedUser
    jnc  login_wrong                ; CF = 0 -> username is different
    ; compare password (including the terminating null) with REPE CMPSB
    INVOKE MyStrLen, ADDR storedPass
    inc  eax
    mov  ecx, eax
    mov  esi, OFFSET passBuf
    mov  edi, OFFSET storedPass
    cld
    repe cmpsb
    jne  login_wrong

    INVOKE MoveCursor, 22, 13
    mColor lightGreen
    mPrint "Login successful. Welcome!"
    mColor white
    mov  eax, 800
    call Delay
    mov  eax, 1
    ret

login_wrong:
    dec  ebx
    INVOKE MoveCursor, 22, 13
    mColor lightRed
    mPrint "Wrong username or password! Attempts left: "
    mov  eax, ebx
    call WriteDec
    mColor white
    mov  eax, 1500
    call Delay
    cmp  ebx, 0
    jg   try_login
    mov  eax, 0
    ret
ENDIF
Login ENDP

;---------------------------------------------------------------------
; ShowMenu
; Clears the screen and prints the dashboard and main menu.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
ShowMenu PROC
    pushad                          ; save all 32-bit registers
    call Clrscr
    mColor lightCyan
    mPrintLn "  =================================================================="
    mPrintLn "               PHARMACY MEDICINE INVENTORY SYSTEM"
    mPrintLn "  =================================================================="
    mColor white

    ; date line
    INVOKE GetLocalTime, ADDR dateNow
    mPrint "   Date: "
    movzx eax, dateNow.wDay
    call WriteDec
    mPrint "/"
    movzx eax, dateNow.wMonth
    call WriteDec
    mPrint "/"
    movzx eax, dateNow.wYear
    call WriteDec

    ; dashboard counts
    mPrint "    |  Medicines: "
    mov  eax, medCount
    call WriteDec
    INVOKE CountAlerts              ; EAX = low, EDX = expired
    mColor yellow
    mPrint "  |  Low: "
    call WriteDec
    mColor lightRed
    mPrint "  |  Expired: "
    mov  eax, edx
    call WriteDec
    mColor white
    call Crlf
    mPrintLn "  ------------------------------------------------------------------"
    mPrintLn "     1. Add New Medicine            7. Delete Medicine"
    mPrintLn "     2. View All Medicines          8. Sort Inventory"
    mPrintLn "     3. Search by Name              9. Stock & Expiry Alerts"
    mPrintLn "     4. Search by ID               10. Inventory Report"
    mPrintLn "     5. Sell Medicine (Bill)       11. Save to File"
    mPrintLn "     6. Restock Medicine            0. Save & Exit"
    mPrintLn "  ------------------------------------------------------------------"
    mPrint "   Enter your choice (0-11): "
    popad                           ; restore all registers
    ret
ShowMenu ENDP

;---------------------------------------------------------------------
; ExitScreen
; Saves the data and shows the session summary.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
ExitScreen PROC
    pushad                          ; save all 32-bit registers
    call Clrscr
    INVOKE SaveInventory
    mColor lightCyan
    mPrintLn "  ======================== SESSION SUMMARY ========================"
    mColor white
    cmp  eax, 1
    jne  exit_save_err
    mPrintLn "   Inventory saved to medicines.dat"
    jmp  exit_stats
exit_save_err:
    mColor lightRed
    mPrintLn "   Warning: inventory could not be saved!"
    mColor white
exit_stats:
    mPrint "   Bills issued   : "
    mov  eax, billCount
    call WriteDec
    call Crlf
    mPrint "   Total sales    : "
    INVOKE PrintMoney, ADDR sessionSales
    call Crlf

    ; session time from GetTickCount (milliseconds)
    INVOKE GetTickCount
    sub  eax, startTicks
    xor  edx, edx
    mov  ebx, 1000
    div  ebx                        ; EAX = seconds
    xor  edx, edx
    mov  ebx, 60
    div  ebx                        ; EAX = minutes, EDX = seconds
    mPrint "   Session time   : "
    call WriteDec
    mPrint " min "
    mov  eax, edx
    call WriteDec
    mPrintLn " sec"
    call Crlf
    mColor lightGreen
    mPrintLn "   Thank you for using the Pharmacy Inventory System. Goodbye!"
    mColor white
    call Crlf
    popad                           ; restore all registers
    ret
ExitScreen ENDP

;---------------------------------------------------------------------
; main
; Program entry: splash, login, loading data and the main menu loop.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
main PROC
    INVOKE GetTickCount
    mov  startTicks, eax
    call Randomize                  ; Irvine random seed
    INVOKE LcgSeed                  ; our LCG seed

    INVOKE ShowSplash
    cmp  eax, 0
    je   quit_now

    INVOKE Login
    cmp  eax, 1
    jne  locked_out

    ;---------- load saved data ----------
    call Clrscr
    INVOKE LoadInventory
    cmp  eax, 1
    je   data_loaded
    cmp  eax, 2
    jne  no_file
    mColor lightRed
    mPrintLn "  The data file is damaged (checksum mismatch). Starting empty."
    mColor white
no_file:
    mPrintLn "  No saved inventory found."
    mPrint "  Load sample medicines for testing? (Y/N): "
    INVOKE ReadYesNo
    cmp  eax, 1
    jne  menu_loop
    INVOKE LoadSampleData
    mColor lightGreen
    mPrintLn "  Sample data loaded."
    mColor white
    call WaitMsg
    jmp  menu_loop
data_loaded:
    mColor lightGreen
    mPrint "  Loaded "
    mov  eax, medCount
    call WriteDec
    mPrintLn " medicine record(s) from medicines.dat"
    mColor white
    call WaitMsg

    ;---------- main menu loop ----------
menu_loop:
    INVOKE ShowMenu
    INVOKE ReadNumberInRange, 0, MENU_ITEMS     ; EAX = choice 0..11
    cmp  eax, 0
    je   exit_program
    call Clrscr

    cmp  eax, 1
    jne  opt_2
    INVOKE AddMedicine
    jmp  option_done
opt_2:
    cmp  eax, 2
    jne  opt_3
    INVOKE ViewMedicines
    jmp  option_done
opt_3:
    cmp  eax, 3
    jne  opt_4
    INVOKE SearchByName
    jmp  option_done
opt_4:
    cmp  eax, 4
    jne  opt_5
    INVOKE SearchById
    jmp  option_done
opt_5:
    cmp  eax, 5
    jne  opt_6
    INVOKE SellMedicine
    jmp  option_done
opt_6:
    cmp  eax, 6
    jne  opt_7
    INVOKE RestockMedicine
    jmp  option_done
opt_7:
    cmp  eax, 7
    jne  opt_8
    INVOKE DeleteMedicine
    jmp  option_done
opt_8:
    cmp  eax, 8
    jne  opt_9
    INVOKE SortMenu
    jmp  option_done
opt_9:
    cmp  eax, 9
    jne  opt_10
    INVOKE ShowAlerts
    jmp  option_done
opt_10:
    cmp  eax, 10
    jne  opt_11
    INVOKE ShowReports
    jmp  option_done
opt_11:
    INVOKE SaveFromMenu             ; only 11 is left (input is validated)

option_done:
    call Crlf
    call WaitMsg
    jmp  menu_loop

exit_program:
    INVOKE ExitScreen
    jmp  quit_now

locked_out:
    call Clrscr
    mColor lightRed
    mPrintLn "  Too many failed attempts. Access denied."
    mColor white
    call Crlf
quit_now:
    exit                            ; Irvine32: return control to Windows
main ENDP

END main
