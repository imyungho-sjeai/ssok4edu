; SSOK_BUILD_CARD_COMPARE_SIMPLE_FILENAME_NO_POPUP_20260921
; 간편 지출품의: 선택한 견적서 읽기 → 품명 첫 칸에서 Win+1 입력
; AutoHotkey v1 지출품의 모듈입니다. Win+1 / Win+5 / Win+2를 이 파일에서 직접 처리합니다.
#If SSOK_Expense_HotkeyContext()
; ------------------------------------------------------------
; 지출품의 전용 Win 단축키
; - Win+1 : 견적서 읽기 / 지출품의 품목 등록
; - Win+5 : 견적서 읽기 / 선택한 유형의 품목 자동 입력 (확장 연결)
; - Win+2 : 계약·거래처·승낙사항 / Win+3 : 개요·지급 방식 / Win+4 : 결재 설정
; Win+1 / Win+5 / Win+2를 이 파일에서 직접 처리합니다.
;
; 별도 #If 컨텍스트를 사용하여 구형 ssok_tool.ahk에 같은 단축키가
; 남아 있어도 AHK의 Duplicate hotkey 파싱 오류가 발생하지 않게 합니다.
; ------------------------------------------------------------
#5::
    KeyWait, LWin
    KeyWait, RWin
    SSOK_QuoteRun()
return

#1::
    SSOK_WinOneTap()
    KeyWait, 1
return

SSOK_WinOneTap() {
    global SSOK_OneTaps, SSOK_OneFirst, SSOK_OneTarget, SSOK_OneResetPending
    global SSOK_CardBusy, SSOK_CardFromWinOne, SSOK_CardStop, SSOK_ExpenseCancel
    if (!SSOK_OneTaps || A_TickCount - SSOK_OneFirst > 1000) {
        SSOK_OneTaps := 0
        SSOK_OneFirst := A_TickCount
        SSOK_OneTarget := WinExist("A")
    }
    SSOK_OneTaps += 1
    if (SSOK_OneTaps >= 3) {
        SetTimer, SSOK_WinOneDispatch, Off
        SSOK_OneResetPending := true
        SSOK_ExpenseCancel := true
        if (SSOK_CardBusy && SSOK_CardFromWinOne)
            SSOK_CardStop := true
        SetTimer, SSOK_WinOneResetDispatch, -10
    } else {
        delay := Max(10, 1000 - (A_TickCount - SSOK_OneFirst))
        SetTimer, SSOK_WinOneDispatch, % -delay
    }
}

SSOK_WinOneDispatch:
    if (GetKeyState("LWin", "P") || GetKeyState("RWin", "P") || GetKeyState("1", "P")) {
        SetTimer, SSOK_WinOneDispatch, -40
        return
    }
    SSOK_OneTaps := 0
    if (SSOK_OneResetPending || SSOK_CardBusy || SSOK_LegacyBusy || !WinActive("ahk_id " . SSOK_OneTarget))
        return
    SSOK_LegacyBusy := true
    try {
        SSOK_Expense_Run()
    } finally {
        SSOK_LegacyBusy := false
    }
return

SSOK_WinOneResetDispatch:
    if (!SSOK_OneResetPending)
        return
    ; A different shortcut owns the shared browser worker.
    if (SSOK_CardBusy && !SSOK_CardFromWinOne) {
        SSOK_OneResetPending := false
        SSOK_OneTaps := 0
        return
    }
    SSOK_ExpenseCancel := true
    if (SSOK_CardBusy)
        SSOK_CardStop := true
    for _, title in ["간편 지출품의", "SSOK Win+1", "쏙 Win+1"] {
        if WinActive(title . " ahk_class #32770 ahk_exe AutoHotkey.exe")
            WinClose
    }
    if (SSOK_CardBusy || SSOK_ExpenseBusy || SSOK_LegacyBusy) {
        SetTimer, SSOK_WinOneResetDispatch, -120
        return
    }
    Gui, SSOKExpense:Destroy
    SSOK_Expense_HideRegisterProgress()
    SSOK_Expense_ResetRegistration()
    SSOK_ExpenseRows := []
    SSOK_ExpenseReady := false
    SSOK_ExpenseStage := ""
    SSOK_OneTaps := 0
    SSOK_OneResetPending := false
    ToolTip, Win+1 초기화 완료 · 화면에 입력된 내용은 유지됩니다.
    SetTimer, SSOK_WinOneClearResetHint, -1800
return

SSOK_WinOneClearResetHint:
    if (!SSOK_CardBusy && !SSOK_ExpenseBusy && !SSOK_LegacyBusy)
        ToolTip
return


#If (SSOK_ExpenseBusy)
Esc::
    SSOK_ExpenseCancel := true
return
#If

SSOK_Expense_Run()
{
    global SSOK_ExpenseBusy, SSOK_ExpenseReady, SSOK_ExpenseRows
    if (SSOK_ExpenseBusy || WinActive("간편 지출품의 - 견적서 확인"))
        return
    global SSOK_QuotePending
    if (SSOK_QuotePending != "") {
        MsgBox, 48, SSOK, Win+5 입력 대기 중입니다. Win+5로 입력하거나 Esc로 취소하세요.
        return
    }
    if (SSOK_Expense_TryTitleTemplate())
        return
    if (SSOK_ExpenseReady)
    {
        SSOK_Expense_Write()
        return
    }
    SSOK_Expense_Capture()
}

SSOK_Expense_TryTitleTemplate()
{
    global SSOK_ExpenseReady, SSOK_OneResetPending
    if (!(WinActive("ahk_exe msedge.exe") || WinActive("ahk_exe chrome.exe")))
        return false
    WinGetTitle, activeTitle, A
    if (!InStr(activeTitle, "에듀파인"))
        return false
    result := SSOK_CardRun(5, "template", "", false, true)
    if (SSOK_OneResetPending || result = "SSOK_SETUP" || result = "")
        return true
    if (result = "SSOK_TEMPLATE_NO_FORM")
        return false
    if (result = "SSOK_TEMPLATE_NO_MATCH")
    {
        if (SSOK_ExpenseReady)
            return false
        MsgBox, 64, 간편 지출품의 Win+1, 제목에 간단 작성의 양식명이나 키워드를 입력하고 Win+1을 누르세요.`n예: 방과후, 공사, 학습준비물, 협의회비, 출장비, 예산요구서`n견적서 품목 입력은 견적서를 먼저 읽은 뒤 사용하세요.
        return true
    }
    if (SubStr(result, 1, 3) = "OK:")
        result := SubStr(result, 4)
    MsgBox, 64, 간편 지출품의 Win+1, %result%
    return true
}

SSOK_Expense_TemplateCatalog()
{
    ; 간단 작성 메뉴의 모든 문서 양식. 별도 업무 도구 바로가기는 제외합니다.
    ; 양식명 | 추가 인식어 | 기존 양식 함수 (본문은 복제하지 않습니다.)
    definitions =
(
일반물품|물품,물품구입|TPL_GoodsGeneral
학습준비물|준비물|TPL_Supplies
도서|도서구입,도서구매|TPL_Book
졸업앨범|앨범|TPL_Album
돌봄교실 간식|돌봄,간식|TPL_CareSnack
비품|비품구입|TPL_Furniture
노후화 환경개선|노후화,환경개선|TPL_OldGoodsImprove
학교 급식|급식,식재료|TPL_SchoolMeal
일반용역|용역|TPL_ServiceGeneral
현장체험 차량임차|현장체험,차량임차|TPL_FieldTripBus
수학여행 용역|수학여행|TPL_SchoolTrip
방과후학교 위탁|방과후|TPL_AfterSchool
통학버스 임차|통학버스|TPL_SchoolBus
청소용역|청소|TPL_CleaningService
협의회비|협의회,회의비,식비,식대,업무추진비,간담회|TPL_MeetingFee
강사비|강사료,강사수당|TPL_LecturerFee
출장비|출장,여비|TPL_TravelFee
상품권|상품권구입|TPL_OtherGift
법인카드사용부|법인카드,카드사용부|TPL_OtherCard
일반공사|공사|TPL_Construction
예산요구서|본예산,예산요구|TPL_BudgetRequest
추가경정예산|추경|TPL_BudgetSupplementary
성립전(목적사업비)|목적사업비성립전,성립전목적사업비|TPL_BudgetPurposeFund
성립전(수익자부담)|수익자부담성립전,성립전수익자부담|TPL_BudgetBeneficiaryFund
과목경정|과목변경|TPL_BudgetSubjectChange
징수(일반)|일반징수,징수결의|TPL_RevenueCollect
징수(현장체험학습)|현장체험학습비징수,현장체험징수|TPL_RevenueFieldTrip
은행이자|이자|TPL_RevenueInterest
전입금|운영비전입금|TPL_RevenueTransfer
수익자 정산|수익자부담금정산,수익자부담정산|TPL_RevenueSettlement
반환(목적사업비)|목적사업비반환,지원금반환|TPL_RevenueRefund
반환(수익자부담)|수익자부담반환,수익자부담금반환|TPL_RevenueRefundBeneficiary
계획수립|계획|TPL_GeneralPlan
행사안내|행사,개최안내|TPL_GeneralEventNotice
국민신문고|민원답변|TPL_NationalPetition
학교장터|S2B|TPL_SchoolMarket
법령근거|법적근거|TPL_LegalBasis
)
    result := []
    for _, line in StrSplit(definitions, "`n", "`r")
    {
        fields := StrSplit(line, "|")
        if (fields.Length() = 3)
            result.Push({label:fields[1], keywords:fields[2], text:Func(fields[3]).Call()})
    }
    return result
}

SSOK_Expense_TemplateJson()
{
    json := "["
    for index, entry in SSOK_Expense_TemplateCatalog()
    {
        json .= (index > 1 ? "," : "") . "{"
        for _, key in ["label", "keywords", "text"]
            json .= (key != "label" ? "," : "") . SSOK_Expense_JsonString(key) . ":" . SSOK_Expense_JsonString(entry[key])
        json .= "}"
    }
    return json . "]"
}

SSOK_Expense_JsonString(value)
{
    value := StrReplace(value, "\", "\\")
    value := StrReplace(value, Chr(34), "\" . Chr(34))
    value := StrReplace(value, "`r", "\r")
    value := StrReplace(value, "`n", "\n")
    value := StrReplace(value, "`t", "\t")
    return Chr(34) . value . Chr(34)
}

SSOK_Expense_GetClipboardHtml()
{
    format := DllCall("RegisterClipboardFormat", "Str", "HTML Format", "UInt")
    if (!format)
        return ""

    ; 복사 직후 Chrome이 잠깐 클립보드를 잡고 있을 수 있어 짧게 재시도합니다.
    Loop, 4
    {
        if DllCall("OpenClipboard", "Ptr", 0)
            break
        Sleep, 25
    }

    if !DllCall("IsClipboardFormatAvailable", "UInt", format)
    {
        try DllCall("CloseClipboard")
        return ""
    }

    html := ""
    hData := DllCall("GetClipboardData", "UInt", format, "Ptr")
    if (hData)
    {
        pData := DllCall("GlobalLock", "Ptr", hData, "Ptr")
        if (pData)
        {
            size := DllCall("GlobalSize", "Ptr", hData, "UPtr")
            if (size > 0)
                html := StrGet(pData, size, "UTF-8")
            DllCall("GlobalUnlock", "Ptr", hData)
        }
    }

    DllCall("CloseClipboard")
    return html
}

SSOK_Expense_Capture(direct := false)
{
    global SSOK_ExpenseRows, SSOK_ExpenseReady, SSOK_ExpenseSource
    global SSOK_ExpenseSourceWindow, SSOK_ExpenseBusy, SSOK_ExpenseStage
    global SSOK_ExpenseCopiedHtml
    SSOK_ExpenseBusy := true
    SSOK_ExpenseSourceWindow := WinExist("A")
    saved := ClipboardAll
    Clipboard := ""
    SendInput, ^c
    ClipWait, 2
    copied := Clipboard
    if (Trim(copied) = "")
    {
        SendInput, ^a
        Sleep, 120
        SendInput, ^c
        ClipWait, 2
        copied := Clipboard
    }

    ; Chrome/Edge 웹표는 일반 텍스트가 깨져도 CF_HTML에는 원래 표 구조가 남아 있습니다.
    ; S2B 전용 최종 fallback에서만 사용합니다.
    SSOK_ExpenseCopiedHtml := SSOK_Expense_GetClipboardHtml()

    Clipboard := saved
    saved := ""
    SSOK_ExpenseBusy := false
    if (copied = "")
    {
        if direct
            MsgBox, 48, Win+5, 견적서 표를 블록 지정하고 Win+5를 다시 눌러 주세요.
        else
            SSOK_Expense_ShowCaptureNotice()
        return
    }
    result := SSOK_Expense_Parse(copied)
    if (result.error != "")
    {
        ; 품명/수량/단가/금액 미인식 안내만 큰 2초 자동종료 창으로 표시
        if (!direct && InStr(result.error, "견적서의 품명, 수량, 단가, 금액이 없습니다."))
            SSOK_Expense_ShowParseMissingNotice()
        else
            MsgBox, 48, 간편 지출품의, % result.error
        return
    }
    SSOK_Expense_ShowParsedRows(result, direct, copied)
}

SSOK_Expense_ShowParsedRows(result, direct := false, copied := "")
{
    global SSOK_ExpenseRows, SSOK_ExpenseSource, SSOK_ExpenseReady, SSOK_ExpenseStage
    if direct
        SSOK_QuoteUnits(result, copied)
    ; 상품 행 뒤에 배송비가 있으면 마지막 행으로 자동 추가합니다.
    SSOK_ExpenseRows := []
    for _, row in result.rows
        SSOK_ExpenseRows.Push(row)
    if (result.shipping > 0)
        SSOK_ExpenseRows.Push({name: "배송비", spec: "", qty: 1, amount: result.shipping, price: result.shipping})
    SSOK_ExpenseSource := result.source
    SSOK_Expense_ResetRegistration()
    SSOK_ExpenseReady := false
    SSOK_ExpenseStage := ""
    SSOK_Expense_Preview(result, direct)
}



; ------------------------------------------------------------
; 견적서 필수 열 미인식 안내
; - 큰 글씨 / 굵게
; - 가운데 정렬
; - 확인 버튼 없음
; - 3초 후 자동 종료
; ------------------------------------------------------------
SSOK_Expense_ShowParseMissingNotice()
{
    Gui, SSOKExpenseParseNotice:Destroy
    Gui, SSOKExpenseParseNotice:+AlwaysOnTop -Caption +ToolWindow +Border
    Gui, SSOKExpenseParseNotice:Color, FFF7DF
    Gui, SSOKExpenseParseNotice:Margin, 18, 20

    ; 4줄을 각각 별도 Text로 분리해 높이 부족으로 잘리지 않도록 함
    Gui, SSOKExpenseParseNotice:Font, s16 Bold, Malgun Gothic
    Gui, SSOKExpenseParseNotice:Add, Text, w620 h36 Center c222222, 견적서의 품명 · 수량 · 단가 · 금액을

    Gui, SSOKExpenseParseNotice:Add, Text, y+1 w620 h36 Center c222222, 찾지 못했습니다.

    Gui, SSOKExpenseParseNotice:Font, s14 Bold, Malgun Gothic
    Gui, SSOKExpenseParseNotice:Add, Text, y+5 w620 h34 Center c222222, 견적서 표를 범위(Block) 지정한 후

    Gui, SSOKExpenseParseNotice:Add, Text, y+1 w620 h34 Center c222222, 품의(Win+1)를 다시 눌러주세요.

    Gui, SSOKExpenseParseNotice:Show, AutoSize Center NoActivate

    SetTimer, SSOKExpenseParseNoticeClose, -2000
}

SSOKExpenseParseNoticeClose:
    Gui, SSOKExpenseParseNotice:Destroy
return

; ------------------------------------------------------------
; Win+1 범위 미지정 안내
; - 큰 글씨
; - 가운데 정렬
; - 확인 버튼 없음
; - 2초 후 자동 종료
; ------------------------------------------------------------
SSOK_Expense_ShowCaptureNotice()
{
    Gui, SSOKExpenseCaptureNotice:Destroy
    Gui, SSOKExpenseCaptureNotice:+AlwaysOnTop -Caption +ToolWindow +Border
    Gui, SSOKExpenseCaptureNotice:Color, FFFBEA
    Gui, SSOKExpenseCaptureNotice:Margin, 18, 16

    ; 한 줄이 길어지지 않도록 3줄로 완전히 분리
    Gui, SSOKExpenseCaptureNotice:Font, s16 Bold, Malgun Gothic
    Gui, SSOKExpenseCaptureNotice:Add, Text, w620 h34 Center c222222, 견적서에서 품목 · 단가 · 금액을 범위 지정한 후

    Gui, SSOKExpenseCaptureNotice:Font, s15 Bold, Malgun Gothic
    Gui, SSOKExpenseCaptureNotice:Add, Text, y+2 w620 h34 Center c222222, 품의(Win+1)를 다시 눌러주세요.

    Gui, SSOKExpenseCaptureNotice:Font, s11 Norm, Malgun Gothic
    Gui, SSOKExpenseCaptureNotice:Add, Text, y+2 w620 h26 Center c555555, 견적서 표 전체를 선택하면 더 정확하게 인식합니다.

    Gui, SSOKExpenseCaptureNotice:Show, AutoSize Center NoActivate

    ; 2초 후 자동 종료
    SetTimer, SSOKExpenseCaptureNoticeClose, -2000
}

SSOKExpenseCaptureNoticeClose:
    Gui, SSOKExpenseCaptureNotice:Destroy
return

; ------------------------------------------------------------
; 견적서 확인 화면 표시 전용 숫자 포맷
; 실제 입력값은 변경하지 않고 천 단위 쉼표만 표시합니다.
; 소수 단가가 있으면 소수점 이하도 그대로 보존합니다.
; 예: 935000 -> 935,000 / 32503.334 -> 32,503.334
; ------------------------------------------------------------
SSOK_Expense_FormatPreviewNumber(value)
{
    s := value . ""

    sign := ""
    if (SubStr(s, 1, 1) = "-")
    {
        sign := "-"
        s := SubStr(s, 2)
    }

    dotPos := InStr(s, ".")
    if (dotPos)
    {
        intPart := SubStr(s, 1, dotPos - 1)
        decPart := SubStr(s, dotPos + 1)
    }
    else
    {
        intPart := s
        decPart := ""
    }

    ; 혹시 기존 쉼표가 들어 있어도 제거 후 다시 정리
    intPart := StrReplace(intPart, ",")
    out := ""

    while (StrLen(intPart) > 3)
    {
        out := "," . SubStr(intPart, -2) . out
        intPart := SubStr(intPart, 1, StrLen(intPart) - 3)
    }

    result := sign . intPart . out

    if (decPart != "")
        result .= "." . decPart

    return result
}

SSOK_Expense_Preview(result, direct := false)
{
    global SSOK_QuotePreview
    SSOK_QuotePreview := direct
    Gui, SSOKExpense:Destroy
    Gui, SSOKExpense:New, +AlwaysOnTop +LabelSSOKExpense +HwndSSOK_ExpensePreviewHwnd, 간편 지출품의 - 견적서 확인
    Gui, SSOKExpense:Font, s9, Malgun Gothic

    displayTotal := SSOK_Expense_FormatPreviewNumber(result.total)
    displayShipping := SSOK_Expense_FormatPreviewNumber(result.shipping)
    displayGrandTotal := SSOK_Expense_FormatPreviewNumber(result.total + result.shipping)
    Gui, SSOKExpense:Add, Text, w980, % result.source . " / 상품 " . result.rows.Length() . "개 / 상품 " . displayTotal . "원, 배송비 " . displayShipping . "원 합계 " . displayGrandTotal . "원"

    ; 확인 표는 공통 6칸만 표시하고, 원행목록 입력 시에만 2칸을 추가합니다.
    ; 견적서에 조달수수료/용도 값이 없으면 두 칸은 빈칸으로 처리합니다.
    Gui, SSOKExpense:Add, ListView, w980 h280 Grid, 품명|규격|수량|단위|단가|금액

    for i, row in result.rows
    {
        displayPrice := SSOK_Expense_FormatPreviewNumber(row.price)
        displayAmount := SSOK_Expense_FormatPreviewNumber(row.amount)
        LV_Add("", row.name, row.spec, row.qty, direct ? row.unit : "개", displayPrice, displayAmount)
    }

    if (result.shipping > 0)
    {
        displayShipping := SSOK_Expense_FormatPreviewNumber(result.shipping)
        LV_Add("", "배송비", "", 1, "개", displayShipping, displayShipping)
    }

    LV_ModifyCol(1, 350)
    LV_ModifyCol(2, 120)
    LV_ModifyCol(3, 55)
    LV_ModifyCol(4, 55)
    LV_ModifyCol(5, 85)
    LV_ModifyCol(6, 85)
    if direct {
        Gui, SSOKExpense:Add, Text, w980, Win+5 전용 | 단위와 합계를 확인하세요. 단위가 불분명하면 개로 표시합니다. 기존 품목은 건너뜁니다.
        Gui, SSOKExpense:Font, s10 Bold, Malgun Gothic
        Gui, SSOKExpense:Add, Button, x16 y+10 w270 h52 gSSOKExpenseArm Default, 품의 자동 입력 (품목·개요·제목)
        Gui, SSOKExpense:Add, Button, x+10 yp w240 h52 gSSOKExpenseItemsArm, 품의서 산출내역만 입력
        Gui, SSOKExpense:Add, Button, x+10 yp w240 h52 gSSOKExpenseCauseArm, 원인행위 품목 입력
        Gui, SSOKExpense:Add, Button, x+10 yp w140 h52 gSSOKExpenseCancel, 취소
    } else {
    Gui, SSOKExpense:Add, Text, w980, 기본 입력: 품명 · 규격 · 수량 · 단위 · 단가 · 금액 / 원행목록만 조달수수료 · 용도(적요) 추가

    ; --------------------------------------------------------
    ; 기존 3개 메뉴 유지 + 우측 소형 원인행위 메뉴 추가
    ; --------------------------------------------------------
    ; --------------------------------------------------------
    ; 하단 버튼: 왼쪽 3개는 촘촘하게, 원인행위는 오른쪽 끝에 작게 분리
    ; --------------------------------------------------------
    Gui, SSOKExpense:Font, s9 Bold, Malgun Gothic
    Gui, SSOKExpense:Add, Button, x16 y+8 w300 h58 gSSOKExpenseArm Default, K-에듀파인 지출품의`n(품목.개요.제목)`n자동 입력하기

    Gui, SSOKExpense:Font, s9 Norm, Malgun Gothic
    Gui, SSOKExpense:Add, Button, x326 yp w200 h58 gSSOKExpenseItemsArm, 품의목록 입력하기`n(행추가 후 실행)

    Gui, SSOKExpense:Add, Button, x536 yp w120 h58 gSSOKExpenseCancel, 취소하기

    ; 원행목록은 다른 버튼과 완전히 분리하여 창 제일 우측에 아주 작게 배치
    Gui, SSOKExpense:Font, s6 Norm, Malgun Gothic
    Gui, SSOKExpense:Add, Button, x930 yp+14 w50 h30 gSSOKExpenseCauseArm, 원행목록`n입력하기
    }

    ; 실제 창 크기로 계산하되 공간이 부족해도 메인 메뉴 오른쪽으로 넘기지 않습니다.
    Gui, SSOKExpense:Show, Hide AutoSize
    expenseDetectHidden := A_DetectHiddenWindows
    DetectHiddenWindows, On
    WinGetPos, , , SSOK_ExpensePreviewW, SSOK_ExpensePreviewH, ahk_id %SSOK_ExpensePreviewHwnd%
    DetectHiddenWindows, %expenseDetectHidden%
    if (SSOK_ExpensePreviewW = "")
        SSOK_ExpensePreviewW := 1000
    if (SSOK_ExpensePreviewH = "")
        SSOK_ExpensePreviewH := 390
    SSOK_GetSidebarAttachedGuiPos(SSOK_ExpensePreviewW, SSOK_ExpensePreviewH, SSOK_ExpensePreviewX, SSOK_ExpensePreviewY, true)
    if (SSOK_ExpensePreviewX = "")
        SSOK_ExpensePreviewX := 0
    if (SSOK_ExpensePreviewY = "")
        SSOK_ExpensePreviewY := 0
    Gui, SSOKExpense:Show, x%SSOK_ExpensePreviewX% y%SSOK_ExpensePreviewY%
}

SSOKExpenseArm:
    SSOK_QuoteArm("all")
return

SSOKExpenseItemsArm:
    SSOK_QuoteArm("items")
return

SSOKExpenseCauseArm:
    SSOK_QuoteArm("cause")
return

SSOKExpenseClose:
SSOKExpenseEscape:
SSOKExpenseCancel:
    SSOK_ExpenseReady := false
    SSOK_ExpenseStage := ""
    SSOK_ExpenseRows := []
    SSOK_ExpensePendingAdd := ""
    Gui, SSOKExpense:Destroy
return

SSOKExpenseClearTip:
    ToolTip
return

SSOK_Expense_Parse11stPdf(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "11번가 PDF(할인 후 금액)"
    clean := RegExReplace(StrReplace(text, Chr(160), " "), "\s+", " ")
    header := "i)No\s*상품번호\s*상품명\s*/\s*상품옵션\s*수\s*량\s*판매가\s*\(할인전금액\)\s*공급가액\s*세액\s*금액"
    start := RegExMatch(clean, header, h)
    if (!start)
        return out
    out.recognized := true
    body := Trim(SubStr(clean, start + StrLen(h)))
    money := "(\d[\d,]*)\s*원"
    pattern := "^(\d+)\s+(\d{8,})\s+(.+?)\s+(\d+)\s+" . money . "\s+" . money . "\s+" . money . "\s+" . money . "(?=\s|$)"
    expected := 1, supplyTotal := 0, vatTotal := 0
    while RegExMatch(body, pattern, row)
    {
        qty := SSOK_Expense_Number(row4)
        sales := SSOK_Expense_Number(row5)
        supply := SSOK_Expense_Number(row6)
        vat := SSOK_Expense_Number(row7)
        amount := SSOK_Expense_Number(row8)
        if (row1 + 0 != expected || qty <= 0 || supply + vat != sales || amount > sales)
        {
            out.error := "11번가 PDF의 " . expected . "번 번호·수량·금액을 확인해 주세요."
            return out
        }
        name := Trim(row3), spec := ""
        split := InStr(name, " / ")
        if (split)
        {
            spec := Trim(SubStr(name, split + 3))
            name := Trim(SubStr(name, 1, split - 1))
        }
        price := SSOK_Expense_CalcExpectedPrice(amount, qty, out)
        if (price = Round(price))
            price := Round(price)
        out.rows.Push({name:name, spec:spec, qty:qty, price:price, amount:amount})
        out.total += amount
        supplyTotal += supply
        vatTotal += vat
        expected++
        body := Trim(SubStr(body, StrLen(row) + 1))
    }
    totals := "^합계\s+" . money . "\s+" . money . "\s+" . money . "(?=\s|$)"
    if (!out.rows.Length())
        out.error := "11번가 PDF에서 품목을 읽지 못했습니다."
    else if RegExMatch(body, totals, total)
    {
        out.quoteTotal := SSOK_Expense_Number(total3)
        if (SSOK_Expense_Number(total1) != supplyTotal || SSOK_Expense_Number(total2) != vatTotal || out.quoteTotal != out.total)
            out.error := "11번가 PDF의 합계가 품목별 금액과 일치하지 않습니다."
        else
        {
            tail := Trim(SubStr(body, StrLen(total) + 1))
            if (tail != "")
            {
                if RegExMatch(tail, "배송비 정보\s+배송비\(선결제\)\s+" . money . "\s+착불배송비\s+" . money, ship)
                    out.shipping := SSOK_Expense_Number(ship1) + SSOK_Expense_Number(ship2)
                if RegExMatch(tail, "총합계 정보\s+총합계\s+" . money, grand)
                    out.grandTotal := SSOK_Expense_Number(grand1)
                if (out.grandTotal && out.grandTotal != out.total + out.shipping)
                    out.error := "11번가 PDF의 총합계가 상품 금액과 배송비의 합과 일치하지 않습니다."
                else if (!out.grandTotal || !InStr(tail, "배송비 정보") || !InStr(tail, "배송비(선결제)"))
                    out.error := "11번가 PDF의 배송비 또는 총합계를 읽지 못했습니다."
            }
        }
    }
    else if (body != "")
        out.error := "11번가 PDF에 읽지 못한 품목 또는 합계가 있습니다."
    return out
}

SSOK_Expense_Parse11stOcr(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "11번가 OCR"
    if !(InStr(text, "상품번호") && InStr(text, "공급가액") && InStr(text, "세액"))
        return out
    lastRow := ""
    pending := ""
    money := "(\d[\d,]*)\s*원?"
    pat := "^\s*(\d+)\s+(\d{8,})\s+(.+?)\s+(\d+)\s+" . money . "\s+" . money . "\s+" . money . "\s+" . money . "\s*$"
    patStart := "^\s*(\d+)\s+(\d{8,})\s+(.+)$"
    for _, raw in StrSplit(StrReplace(text, "`r"), "`n")
    {
        line := Trim(raw, " `t" . Chr(160))
        if (line = "")
            continue
        if (pending != "")
        {
            line := pending . " " . line
            pending := ""
        }
        if RegExMatch(line, pat, m)
        {
            qty := SSOK_Expense_Number(m4)
            amount := SSOK_Expense_Number(m8)
            if (qty > 0 && amount > 0)
            {
                price := (amount = qty * Round(amount / qty)) ? Round(amount / qty) : Round(amount / qty, 0)
                name := RegExReplace(Trim(m3), "(\d)\s*m[!t]", "$1ml")
                name := RegExReplace(name, "(\d)\.\s+(\d)", "$1.$2")
                row := {name: name, spec: "", qty: qty, price: price, amount: amount}
                out.rows.Push(row)
                out.total += amount
                lastRow := row
            }
            continue
        }
        if RegExMatch(line, patStart)
        {
            pending := line
            continue
        }
        if RegExMatch(line, "^(합계|배송비|착불배송비|총합계)")
        {
            lastRow := ""
            if RegExMatch(line, "배송비\(선결제\)\s*" . money, sh)
                out.shipping += SSOK_Expense_Number(sh1)
            continue
        }
        if (IsObject(lastRow) && !RegExMatch(line, "^\(?할인전금액\)?$"))
        {
            cont := RegExReplace(line, "(\d)\s*m!", "$1ml")
            sep := (RegExMatch(lastRow.name, "[가-힣]$") && RegExMatch(cont, "^[가-힣]")) ? "" : " "
            lastRow.name := Trim(lastRow.name . sep . cont)
        }
    }
    if (out.rows.Length() > 0)
        out.recognized := true
    return out
}

SSOK_Expense_Parse(text)
{
    pdfResult := SSOK_Expense_Parse11stPdf(text)
    if IsObject(pdfResult) && pdfResult.recognized
        return pdfResult
    ocrResult := SSOK_Expense_Parse11stOcr(text)
    if IsObject(ocrResult) && ocrResult.recognized
        return ocrResult

    out := {rows: [], source: "", total: 0, shipping: 0, quoteTotal: 0, grandTotal: 0, fractional: false, error: ""}
    text := StrReplace(text, "`r")
    if (InStr(text, "상품번호") && InStr(text, "세액"))
        out.source := "11번가"
    else if (InStr(text, "공급자명") && InStr(text, "공급합계"))
    {
        ; 지마켓은 HTML 표에서 복사한 탭 형식과 PDF에서 복사한 세로 형식이
        ; 같은 견적서라도 서로 다르게 들어올 수 있습니다.
        ; 7열 고정/1<TAB> 여부로 나누지 않고 공통 파서에서 둘 다 처리합니다.
        return SSOK_Expense_ParseGmarketUniversal(text)
    }
    else
    {
        ; G마켓/11번가가 아니면 표의 머리글을 읽는 범용 견적서 파서로 처리합니다.
        return SSOK_Expense_ParseGenericTable(text)
    }
    ended := false
    expected := 1
    for _, line in StrSplit(text, "`n")
    {
        line := Trim(line, " `t" . Chr(160))
        if (line = "")
            continue
        if (SubStr(line, 1, 1) = "|")
        {
            line := Trim(line, "|")
            line := Trim(RegExReplace(line, " *\| *", "`t"), " `t")
        }
        if (RegExMatch(line, "^배송비(?:\(선결제\))?[\s|]+([\d,]+)원?", ship))
            out.shipping := StrReplace(ship1, ",") + 0

        ; 원본 견적서 합계도 읽어 파싱 결과와 대조합니다.
        if (RegExMatch(line, "^합계"))
        {
            nums := []
            posNum := 1
            while (posNum := RegExMatch(line, "([\d,]+)원", n, posNum))
            {
                nums.Push(StrReplace(n1, ",") + 0)
                posNum += StrLen(n)
            }
            if (nums.Length())
                out.quoteTotal := nums[nums.Length()]
        }

        if (RegExMatch(line, "^총 구매금액[\s|]+([\d,]+)원?", gm))
            out.grandTotal := StrReplace(gm1, ",") + 0

        if (RegExMatch(line, "^(합계|배송비|총합계|총 구매금액|\*)"))
        {
            ended := true
            continue
        }
        if (ended)
            continue
        if (RegExMatch(line, "^\d+[\t ]"))
        {
            cells := StrSplit(line, "`t")
            for i, cell in cells
                cells[i] := Trim(cell, " " . Chr(160))
            while (cells.Length() && cells[cells.Length()] = "")
                cells.Pop()
            need := (out.source = "11번가" ? 8 : 7)
            if (cells.Length() != need || !RegExMatch(cells[1], "^\d+$"))
            {
                out.error := "상품 행의 열을 구분하지 못했습니다. 원본 견적서 표에서 복사해 주세요. 문제 행: " . line
                return out
            }
            if (cells[1] + 0 != expected)
            {
                out.error := "상품 번호가 1번부터 연속되지 않습니다. 전체 상품 내역을 다시 선택해 주세요."
                return out
            }
            expected++
            name := cells[out.source = "11번가" ? 3 : 2]
            qty := SSOK_Expense_Number(cells[4])
            amount := SSOK_Expense_Number(cells[need])
            if (name = "" || qty = "" || qty <= 0 || amount = "" || amount < 0)
            {
                out.error := "상품명·수량·금액을 확인해 주세요. 문제 행: " . line
                return out
            }
            ; K-에듀파인은 소수 단가 × 수량 결과의 소수 부분을 버릴 수 있습니다.
            ; 일반 반올림으로 6자리 단가를 만들면 목표금액보다 1원 작아질 수 있으므로,
            ; 나누어떨어지지 않는 경우 단가를 소수 6자리에서 "올림"하여
            ; 예상금액이 견적서의 원래 공급합계와 정확히 맞도록 합니다.
            price := SSOK_Expense_CalcExpectedPrice(amount, qty, out)
        if (price = Round(price))
            price := Round(price)

            out.rows.Push({name: name, spec: "", qty: qty, amount: amount, price: price})
            out.total += amount
        }
        else if (out.source = "지마켓" && out.rows.Length())
        {
            ; 지마켓의 상품 바로 다음 줄에 표시되는 필수선택/추가구성/색상은
            ; 상품명에 붙이지 않고 K에듀파인 "규격" 값으로 보존합니다.
            option := Trim(RegExReplace(line, "\t+", " "))
            if (option != "" && !RegExMatch(option, "^[-: ]+$"))
            {
                idx := out.rows.Length()
                if (out.rows[idx].spec = "")
                    out.rows[idx].spec := option
                else
                    out.rows[idx].spec .= " / " . option
            }
        }
    }
    if (!out.rows.Length())
    {
        out.error := "읽을 수 있는 상품 행이 없습니다. 원본 견적서의 표를 선택해 주세요."
        return out
    }

    ; 상품 합계가 원본 합계와 다르면 자동입력을 시작하지 않습니다.
    if (out.quoteTotal > 0 && Round(out.total) != Round(out.quoteTotal))
    {
        out.error := "견적서 상품 합계 검증에 실패했습니다.`n원본 합계: " . out.quoteTotal . "원`n인식 합계: " . out.total . "원`n자동입력을 중단합니다."
        return out
    }

    ; 총 구매금액 = 상품합계 + 배송비 검증
    if (out.grandTotal > 0 && Round(out.total + out.shipping) != Round(out.grandTotal))
    {
        out.error := "견적서 총 구매금액 검증에 실패했습니다.`n원본 총 구매금액: " . out.grandTotal . "원`n인식 금액: " . (out.total + out.shipping) . "원`n자동입력을 중단합니다."
        return out
    }

    return out
}


; ============================================================================
; G마켓 HTML / PDF 공통 파서
;
; 지원 형식
; 1) HTML 표 복사: 번호<TAB>상품명<TAB>공급자명<TAB>수량<TAB>공급가액<TAB>할인금액<TAB>공급합계
; 2) PDF 복사: 위 각 셀이 줄바꿈되어 세로로 내려오는 형식
; 3) Markdown/파이프 표: | 번호 | 상품명 | ... |
;
; 핵심은 행의 열 개수를 고정하지 않는 것입니다.
; 탭/줄바꿈/파이프를 모두 셀 토큰으로 만든 뒤
; "수량 + 공급가액 + 할인금액 + 공급합계" 패턴으로 각 상품행을 확정합니다.
; ============================================================================
SSOK_Expense_ParseGmarketUniversal(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "지마켓(HTML/PDF 자동인식)"

    text := StrReplace(text, "`r")
    tokens := []

    for _, rawLine in StrSplit(text, "`n")
    {
        line := Trim(rawLine, " `t" . Chr(160))
        if (line = "")
            continue

        ; Markdown 표라면 파이프를 실제 셀 구분자로 취급합니다.
        isPipe := (SubStr(line, 1, 1) = "|")
        if (isPipe)
        {
            line := Trim(line, "|")
            parts := StrSplit(line, "|")
        }
        else if InStr(line, "`t")
        {
            parts := StrSplit(line, "`t")
        }
        else
        {
            parts := [line]
        }

        for _, part in parts
        {
            cell := Trim(part, " `t" . Chr(160))
            cell := StrReplace(cell, Chr(160), " ")
            cell := StrReplace(cell, "　", " ")
            cell := RegExReplace(cell, "[ `t]+", " ")
            cell := Trim(cell)

            if (cell = "")
                continue

            ; Markdown 정렬선은 데이터가 아닙니다.
            if RegExMatch(cell, "^:?-{2,}:?$")
                continue

            tokens.Push(cell)
        }
    }

    if (tokens.Length() < 8)
    {
        out.error := "지마켓 견적서의 상품 표를 충분히 읽지 못했습니다."
        return out
    }

    ; HTML에서는 머리글이 여러 셀, 일부 브라우저/복사 방식에서는 한 셀로
    ; 붙어서 들어올 수 있으므로 '공급합계'가 포함된 토큰까지만 머리글로 봅니다.
    headerEnd := 0
    Loop, % tokens.Length()
    {
        if InStr(tokens[A_Index], "공급합계")
        {
            headerEnd := A_Index
            break
        }
    }

    if (!headerEnd)
    {
        out.error := "지마켓 견적서의 '공급합계' 머리글을 찾지 못했습니다."
        return out
    }

    pos := headerEnd + 1
    while (pos <= tokens.Length() && Trim(tokens[pos]) != "1")
        pos++

    if (pos > tokens.Length())
    {
        out.error := "지마켓 견적서에서 1번 상품을 찾지 못했습니다."
        return out
    }

    expected := 1

    while (pos <= tokens.Length())
    {
        ; 다음 상품 번호를 찾습니다. 옵션에 포함된 '00_...' 같은 값은
        ; 정확히 숫자 하나와 같지 않으므로 상품번호로 오인하지 않습니다.
        while (pos <= tokens.Length() && Trim(tokens[pos]) != expected . "")
            pos++

        if (pos > tokens.Length())
            break

        pos++
        if (pos > tokens.Length())
            break

        ; 번호 바로 다음 셀이 상품명입니다. HTML/Markdown 표에서는 셀 하나,
        ; PDF 세로 복사에서도 첫 다음 줄이 상품명으로 들어옵니다.
        name := Trim(tokens[pos])
        if (name = "" || RegExMatch(name, "^\\d+$") || SSOK_Expense_IsWonLine(name))
        {
            out.error := "지마켓 견적서의 " . expected . "번 상품명을 읽지 못했습니다."
            return out
        }

        pos++
        qtyPos := 0
        qty := ""
        finalAmount := ""

        ; 공급자명은 한 셀/여러 줄 모두 무시하고,
        ; 수량 + 공급가액 + 할인금액 + 공급합계가 연속되는 위치를 찾습니다.
        scan := pos
        scanLimit := Min(tokens.Length() - 3, pos + 30)
        while (scan <= scanLimit)
        {
            qText := Trim(tokens[scan])
            q := SSOK_Expense_Number(qText)

            if (q != "" && q > 0 && !InStr(qText, "원")
                && SSOK_Expense_IsWonLine(tokens[scan + 1])
                && SSOK_Expense_IsWonLine(tokens[scan + 2])
                && SSOK_Expense_IsWonLine(tokens[scan + 3]))
            {
                supplyAmount := SSOK_Expense_Number(tokens[scan + 1])
                discountAmount := SSOK_Expense_Number(tokens[scan + 2])
                totalAmount := SSOK_Expense_Number(tokens[scan + 3])

                ; 지마켓은 공급가액 - 할인금액 = 공급합계입니다.
                if (supplyAmount != "" && discountAmount != "" && totalAmount != ""
                    && Round(supplyAmount - discountAmount) = Round(totalAmount))
                {
                    qtyPos := scan
                    qty := q
                    finalAmount := totalAmount
                    break
                }
            }
            scan++
        }

        if (!qtyPos)
        {
            out.error := "지마켓 견적서의 " . expected . "번 상품에서 수량·공급가액·할인금액·공급합계를 읽지 못했습니다."
            return out
        }

        price := SSOK_Expense_CalcExpectedPrice(finalAmount, qty, out)

        ; 공급합계 다음부터 다음 상품번호 전까지는 선택옵션/추가구성입니다.
        spec := ""
        seek := qtyPos + 4
        nextNoPos := 0
        while (seek <= tokens.Length())
        {
            cell := Trim(tokens[seek])

            if (cell = (expected + 1) . "")
            {
                nextNoPos := seek
                break
            }

            if RegExMatch(cell, "^(합계|배송비|총합계|총 구매금액|결제금액|주문금액)")
                break

            ; 금액과 순수 숫자는 옵션에서 제외합니다.
            if (cell != "" && !SSOK_Expense_IsWonLine(cell) && !RegExMatch(cell, "^\\d+(?:\\.\\d+)?$"))
            {
                if (spec = "")
                    spec := cell
                else
                    spec .= " / " . cell
            }
            seek++
        }

        out.rows.Push({name:name, spec:spec, qty:qty, amount:finalAmount, price:price})
        out.total += finalAmount
        expected++

        if (!nextNoPos)
            break
        pos := nextNoPos
    }

    if (!out.rows.Length())
        out.error := "읽을 수 있는 상품 행이 없습니다. 지마켓 상품 표 전체를 선택해 주세요."

    return out
}


; ============================================================================
; G마켓 계열 PDF 세로형 파서
;
; PDF에서 표를 복사했을 때 아래처럼 셀 내용이 세로로 풀리는 형태를 처리합니다.
;
; 번호
; 상품명 / 필수선택 / 추가구성
; 공급자명
; 수량
; 공급가액
; 할인금액
; 공급합계
; 1
; 상품명
; 공급자명(여러 줄 가능)
; 8
; 30,400원
; 2,000원
; 28,400원
; 선택옵션(있을 수 있음)
; 2
; ...
;
; 핵심:
; - 상품명은 번호 바로 다음의 첫 텍스트를 사용
; - 공급자명은 몇 줄로 갈라져도 무시
; - "수량 + 공급가액 + 할인금액 + 공급합계" 4줄 패턴을 찾아 행을 확정
; - K-에듀파인 금액은 할인 반영 후 "공급합계"를 사용
; - 공급합계 뒤 다음 상품번호 전까지의 텍스트는 규격/옵션으로 보존
; ============================================================================
SSOK_Expense_ParseGmarketPdfVertical(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "지마켓 PDF(구형 세로형 파서)"

    text := StrReplace(text, "`r")
    rawLines := StrSplit(text, "`n")
    lines := []

    for _, raw in rawLines
    {
        line := Trim(raw, " `t" . Chr(160))
        if (line = "")
            continue

        line := StrReplace(line, Chr(160), " ")
        line := StrReplace(line, "　", " ")
        line := RegExReplace(line, "[ `t]+", " ")
        lines.Push(Trim(line))
    }

    if (lines.Length() < 10)
    {
        out.error := "지마켓 PDF의 상품 표를 충분히 읽지 못했습니다."
        return out
    }

    ; 헤더 확인
    headerOK := false
    headerEnd := 0
    Loop, % lines.Length()
    {
        s := lines[A_Index]
        if (InStr(s, "공급합계"))
        {
            headerEnd := A_Index
            headerOK := true
            break
        }
    }

    if (!headerOK)
    {
        out.error := "지마켓 PDF의 '공급합계' 머리글을 찾지 못했습니다."
        return out
    }

    ; 첫 상품 번호 1 찾기
    pos := headerEnd + 1
    while (pos <= lines.Length() && Trim(lines[pos]) != "1")
        pos++

    if (pos > lines.Length())
    {
        out.error := "지마켓 PDF에서 1번 상품을 찾지 못했습니다."
        return out
    }

    expected := 1

    while (pos <= lines.Length())
    {
        ; 현재 행 번호가 맞는 위치를 찾습니다.
        while (pos <= lines.Length() && Trim(lines[pos]) != expected . "")
            pos++

        if (pos > lines.Length())
            break

        rowNoPos := pos
        pos++

        if (pos > lines.Length())
            break

        ; 번호 바로 다음 첫 텍스트를 상품명으로 사용합니다.
        name := Trim(lines[pos])
        if (name = "" || RegExMatch(name, "^\d+$") || SSOK_Expense_IsWonLine(name))
        {
            out.error := "지마켓 PDF의 " . expected . "번 상품명을 읽지 못했습니다."
            return out
        }

        pos++
        qtyPos := 0
        qty := ""
        supplyAmount := ""
        discountAmount := ""
        finalAmount := ""

        ; 공급자명은 여러 줄일 수 있으므로 건너뛰면서
        ; 수량 + 공급가액 + 할인금액 + 공급합계 패턴을 찾습니다.
        scan := pos
        while (scan + 3 <= lines.Length())
        {
            qText := Trim(lines[scan])
            q := SSOK_Expense_Number(qText)

            if (q != "" && q > 0 && !InStr(qText, "원")
                && SSOK_Expense_IsWonLine(lines[scan + 1])
                && SSOK_Expense_IsWonLine(lines[scan + 2])
                && SSOK_Expense_IsWonLine(lines[scan + 3]))
            {
                s1 := SSOK_Expense_Number(lines[scan + 1])
                s2 := SSOK_Expense_Number(lines[scan + 2])
                s3 := SSOK_Expense_Number(lines[scan + 3])

                ; 이 견적서 구조에서는 공급가액 - 할인금액 = 공급합계입니다.
                ; 수식이 맞는 패턴을 우선 채택하여 다른 숫자를 수량으로 오인하지 않게 합니다.
                if (s1 != "" && s2 != "" && s3 != "" && Round(s1 - s2) = Round(s3))
                {
                    qtyPos := scan
                    qty := q
                    supplyAmount := s1
                    discountAmount := s2
                    finalAmount := s3
                    break
                }
            }

            ; 다음 품목 번호까지 갔는데 가격 패턴을 못 찾았으면 현재 행 실패
            if (scan > pos && Trim(lines[scan]) = (expected + 1) . "")
                break

            scan++
        }

        if (!qtyPos)
        {
            out.error := "지마켓 PDF의 " . expected . "번 상품에서 수량·공급가액·할인금액·공급합계를 읽지 못했습니다."
            return out
        }

        if (qty <= 0 || finalAmount < 0)
        {
            out.error := "지마켓 PDF의 " . expected . "번 상품 수량 또는 공급합계가 올바르지 않습니다."
            return out
        }

        price := SSOK_Expense_CalcExpectedPrice(finalAmount, qty, out)

        ; 공급합계 뒤의 옵션/추가구성은 다음 상품 번호 전까지 규격으로 저장합니다.
        spec := ""
        afterPrice := qtyPos + 4
        nextNoPos := 0
        seek := afterPrice
        while (seek <= lines.Length())
        {
            s := Trim(lines[seek])

            if (s = (expected + 1) . "")
            {
                nextNoPos := seek
                break
            }

            ; 마지막 상품 뒤의 합계/배송비 영역은 옵션으로 넣지 않습니다.
            if RegExMatch(s, "^(합계|배송비|총합계|총 구매금액|결제금액|주문금액)")
                break

            ; 금액/숫자만 있는 잔여값은 규격에서 제외
            if (s != "" && !SSOK_Expense_IsWonLine(s) && !RegExMatch(s, "^\d+(?:\.\d+)?$"))
            {
                if (spec = "")
                    spec := s
                else
                    spec .= " / " . s
            }

            seek++
        }

        out.rows.Push({name:name, spec:spec, qty:qty, amount:finalAmount, price:price})
        out.total += finalAmount

        expected++

        if (!nextNoPos)
            break

        pos := nextNoPos
    }

    if (!out.rows.Length())
        out.error := "읽을 수 있는 상품 행이 없습니다. 지마켓 PDF 상품 표 전체를 선택해 주세요."

    return out
}

SSOK_Expense_IsWonLine(s)
{
    ; HTML/Markdown 복사 시 금액이 **28,400원**처럼 강조 기호를 포함할 수 있습니다.
    s := StrReplace(s, "*")
    s := Trim(s, " `t" . Chr(160))
    return RegExMatch(s, "^\d[\d,]*(?:\.\d+)?\s*원$")
}


; ============================================================================
; 범용 견적서 표 파서
;
; 지원 예:
;   No / 품명 / Description of goods / 수량 / Quantity / 금액 / Amount
;      / 부가세 / VAT / 합계 / Total
;
;   No / 품목·규격 / 단위 / 수량 / 단가 / 공급가 / 세액 / 합계
;
; 규칙:
;   - 최종 합계(Total/합계)를 실제 금액으로 사용
;   - 단가 = 최종 합계 / 수량
;   - 규격 열이 따로 있으면 규격 입력, 없으면 빈칸
;   - 단위는 원본과 관계없이 K-에듀파인에서 항상 "개"
;   - 금액 = 견적서의 원래 최종 합계
;   - 조달수수료 / 용도(적요)는 빈칸으로 유지
; ============================================================================
SSOK_Expense_BookPdfBibliography(text, ByRef title, ByRef spec)
{
    ; Exact bibliography verified against the supplied 2026-09-30 book-list PDF.
    ; Do not infer author/title boundaries for unknown undelimited text.
    static catalog := ""
    if !IsObject(catalog)
    {
        catalog := {}
        catalog["과학하는마음임지한제철소"] := {title:"과학하는 마음", spec:"임지한 / 제철소"}
        catalog["아무튼,인터뷰은유제철소"] := {title:"아무튼, 인터뷰", spec:"은유 / 제철소"}
        catalog["어떻게과학을사랑하지않을수있겠어이윤종어크로스"] := {title:"어떻게 과학을 사랑하지 않을 수 있겠어", spec:"이윤종 / 어크로스"}
        catalog["여자가사랑한여자들이예지위즈덤하우스"] := {title:"여자가 사랑한 여자들", spec:"이예지 / 위즈덤하우스"}
        catalog["죽음을인터뷰하다박산호쌤앤파커스"] := {title:"죽음을 인터뷰하다", spec:"박산호 / 쌤앤파커스"}
        catalog["나,블루칼라여자박정연한겨레출판"] := {title:"나, 블루칼라 여자", spec:"박정연 / 한겨레출판"}
        catalog["우리의실패가쌓여우주가된다김지은휴머니스트"] := {title:"우리의 실패가 쌓여 우주가 된다", spec:"김지은 / 휴머니스트"}
        catalog["드라마만드는여자들백시원느린서재"] := {title:"드라마 만드는 여자들", spec:"백시원 / 느린서재"}
        catalog["우리의활보는사치가아니야김지우휴머니스트"] := {title:"우리의 활보는 사치가 아니야", spec:"김지우 / 휴머니스트"}
        catalog["가난한아이들은어떻게어른이되는가강지나돌베개"] := {title:"가난한 아이들은 어떻게 어른이 되는가", spec:"강지나 / 돌베개"}
        catalog["그리고,터지다박희정파시클"] := {title:"그리고, 터지다", spec:"박희정 / 파시클"}
        catalog["논픽션글쓰기전설들조문희외서해문집"] := {title:"논픽션 글쓰기 전설들", spec:"조문희 외 / 서해문집"}
        catalog["자존가들김지수어떤책"] := {title:"자존가들", spec:"김지수 / 어떤책"}
        catalog["위대한대화김지수생각의힘"] := {title:"위대한 대화", spec:"김지수 / 생각의힘"}
        catalog["가난한도시생활자의서울산책김윤영후마니타스"] := {title:"가난한 도시생활자의 서울 산책", spec:"김윤영 / 후마니타스"}
        catalog["기다리기에는내일이너무가까워서문숙희동녘"] := {title:"기다리기에는 내일이 너무 가까워서", spec:"문숙희 / 동녘"}
        catalog["우리가명함이없지일을안했냐경향신문젠더기획팀휴머니스트"] := {title:"우리가 명함이 없지 일을 안 했냐", spec:"경향신문 젠더기획팀 / 휴머니스트"}
        catalog["크게그린사람은유한겨레출판"] := {title:"크게 그린 사람", spec:"은유 / 한겨레출판"}
        catalog["내일을위한내일이다혜창비"] := {title:"내일을 위한 내 일", spec:"이다혜 / 창비"}
        catalog["멋있으면다언니황선우이봄"] := {title:"멋있으면 다 언니", spec:"황선우 / 이봄"}
        catalog["새마음으로이슬아헤엄"] := {title:"새 마음으로", spec:"이슬아 / 헤엄"}
        catalog["자기인생의철학자들김지수어떤책"] := {title:"자기 인생의 철학자들", spec:"김지수 / 어떤책"}
        catalog["있지만없는아이들은유창비"] := {title:"있지만 없는 아이들", spec:"은유 / 창비"}
        catalog["사람을기록하는인터뷰글쓰기:할머니이야기를들려주세요은정아산지니"] := {title:"사람을 기록하는 인터뷰 글쓰기: 할머니 이야기를 들려주세요", spec:"은정아 / 산지니"}
    }
    key := RegExReplace(text, "\s+", "")
    if !catalog.HasKey(key)
        return false
    title := catalog[key].title
    spec := catalog[key].spec
    return true
}

SSOK_Expense_ParseBookPdf(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "도서 PDF 견적서"
    clean := RegExReplace(StrReplace(StrReplace(text, Chr(160), " "), "`r"), "\s+", " ")
    header := "번호\s*도서명\s*저자\s*출판사\s*정가\s*단가\s*수량\s*금액"
    start := RegExMatch(clean, header, matchedHeader)
    if (!start)
        return out
    out.recognized := true
    body := Trim(SubStr(clean, start + StrLen(matchedHeader)))
    money := "(?:\d{1,3}(?:,\d{3})+|\d+)"
    pattern := "^(\d+)\s*(.+?)\s*(" . money . ")\s+(" . money . ")\s+(\d+)\s+(" . money . ")(?=\s|$)"
    expected := 1, quantity := 0
    while RegExMatch(body, pattern, row)
    {
        if (row1 + 0 != expected)
        {
            out.error := "도서 견적서 번호가 연속되지 않습니다. 예상 번호: " . expected
            return out
        }
        name := Trim(row2)
        listPrice := SSOK_Expense_Number(row3)
        price := SSOK_Expense_Number(row4)
        qty := SSOK_Expense_Number(row5)
        amount := SSOK_Expense_Number(row6)
        if (name = "" || qty <= 0 || price <= 0 || listPrice < price || price * qty != amount)
        {
            out.error := "도서 견적서 " . expected . "번의 단가 × 수량과 금액을 확인해 주세요."
            return out
        }
        spec := ""
        SSOK_Expense_BookPdfBibliography(name, name, spec)
        out.rows.Push({name:name, spec:spec, qty:qty, amount:amount, price:price})
        out.total += amount
        quantity += qty
        expected++
        body := Trim(SubStr(body, StrLen(row) + 1))
    }
    if (!out.rows.Length())
    {
        out.error := "도서 PDF 견적서의 도서명·단가·수량·금액을 읽지 못했습니다."
        return out
    }
    if RegExMatch(body, "^(?:합계\s*)?(\d+)\s+(" . money . ")\s*(?:원)?$", totals)
    {
        out.quoteTotal := SSOK_Expense_Number(totals2)
        if (totals1 + 0 != quantity || out.quoteTotal != out.total)
            out.error := "도서 견적서의 합계가 일치하지 않습니다.`n인식 수량: " . quantity . "권 / 인식 금액: " . out.total . "원"
    }
    else if (body != "")
        out.error := "도서 견적서에 읽지 못한 행 또는 합계가 있습니다. 전체 표를 다시 복사해 주세요."
    return out
}


SSOK_Expense_ParseCraftPdf(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "PDF 견적서(제품명/규격/수량/단가/금액)"
    lines := []
    for _, raw in StrSplit(StrReplace(text, "`r"), "`n")
    {
        line := Trim(raw, " `t" . Chr(160))
        if (line != "")
            lines.Push(line)
    }
    start := 0, supplyMode := false
    Loop, % lines.Length() - 5
    {
        i := A_Index
        header := ""
        Loop, 6
            header .= RegExReplace(lines[i + A_Index - 1], "\s+", "") . "|"
        if RegExMatch(header, "i)^NO\.?\|제품명\|규격\|수량\|단가\|금액\|$")
        {
            start := i + 6
            break
        }
        if (header = "번호|품목|규격/단위|수량|단가|공급가액|"
            && i + 6 <= lines.Length() && RegExReplace(lines[i + 6], "\s+", "") = "비고")
        {
            start := i + 7
            supplyMode := true
            out.source := "PDF 견적서(품목/규격단위/공급가액/비고)"
            break
        }
    }
    if (!start)
        return out
    out.recognized := true
    pos := start, expected := 1, quantity := 0
    money := "^\d[\d,]*(?:\.\d+)?(?:\s*원)?$"
    while (pos <= lines.Length())
    {
        compact := RegExReplace(lines[pos], "\s+", "")
        if (compact = "합계" || (supplyMode && compact = "공급가액"))
            break
        if (lines[pos] != expected . "")
        {
            out.error := "PDF 견적서 품목 번호를 확인해 주세요. 예상 번호: " . expected
            return out
        }
        pos++
        ; 비어 있는 공급가액 행의 '-' 표시도 건너뜁니다.
        if (supplyMode && pos <= lines.Length() && lines[pos] = "-")
            pos++
        ; PDF의 빈 행은 번호만 복사됩니다.
        if (pos <= lines.Length() && (lines[pos] = (expected + 1) . "" || RegExReplace(lines[pos], "\s+", "") = "합계" || (supplyMode && RegExReplace(lines[pos], "\s+", "") = "공급가액")))
        {
            expected++
            continue
        }
        fields := []
        while (pos <= lines.Length() && !RegExMatch(lines[pos], money))
        {
            if (RegExReplace(lines[pos], "\s+", "") = "합계" || (supplyMode && RegExReplace(lines[pos], "\s+", "") = "공급가액"))
                break
            fields.Push(RegExReplace(lines[pos], "[ `t]+", " "))
            pos++
        }
        if (!fields.Length() || pos + 2 > lines.Length()
            || !RegExMatch(lines[pos], money) || !RegExMatch(lines[pos + 1], money) || !RegExMatch(lines[pos + 2], money))
        {
            out.error := "PDF 견적서의 " . expected . "번 품명·수량·단가·금액을 확인해 주세요."
            return out
        }
        qty := SSOK_Expense_Number(lines[pos])
        price := SSOK_Expense_Number(lines[pos + 1])
        amount := SSOK_Expense_Number(lines[pos + 2])
        if (qty <= 0 || price < 0 || Abs(qty * price - amount) > 0.01)
        {
            out.error := "PDF 견적서의 " . expected . "번 수량 × 단가와 금액이 일치하지 않습니다."
            return out
        }
        name := fields[1], spec := ""
        Loop, % fields.Length() - 1
            spec .= (spec = "" ? "" : " / ") . fields[A_Index + 1]
        out.rows.Push({name:name, spec:spec, qty:qty, amount:amount, price:price})
        out.total += amount
        quantity += qty
        pos += 3
        ; 비고는 규격에 붙이지 않습니다. 다음 번호 또는 합계에서 멈춥니다.
        if (supplyMode)
        {
            while (pos <= lines.Length() && !RegExMatch(lines[pos], "^\d+$")
                && RegExReplace(lines[pos], "\s+", "") != "공급가액"
                && RegExReplace(lines[pos], "\s+", "") != "합계")
                pos++
        }
        expected++
    }
    if (!out.rows.Length())
        out.error := "PDF 견적서에서 품목을 찾지 못했습니다."
    else if (pos <= lines.Length())
    {
        if (supplyMode)
        {
            if (pos + 1 > lines.Length() || !RegExMatch(lines[pos + 1], money))
                out.error := "PDF 견적서의 공급가액 합계를 확인해 주세요."
            else
            {
                out.quoteTotal := SSOK_Expense_Number(lines[pos + 1])
                if (out.quoteTotal != out.total)
                    out.error := "PDF 견적서의 공급가액 합계가 품목별 금액과 일치하지 않습니다."
            }
        }
        else if (pos + 2 > lines.Length() || !RegExMatch(lines[pos + 1], money) || !RegExMatch(lines[pos + 2], money))
            out.error := "PDF 견적서의 합계 수량과 금액을 확인해 주세요."
        else
        {
            out.quoteTotal := SSOK_Expense_Number(lines[pos + 2])
            if (SSOK_Expense_Number(lines[pos + 1]) != quantity || out.quoteTotal != out.total)
                out.error := "PDF 견적서의 합계가 품목별 수량·금액과 일치하지 않습니다."
        }
    }
    return out
}

SSOK_Expense_ParseExperiencePdf(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "PDF 견적서(번호 없는 품명/규격/수량/단가/금액/비고)"
    lines := []
    for _, raw in StrSplit(StrReplace(text, "`r"), "`n")
    {
        line := Trim(raw, " `t" . Chr(160))
        if (line != "")
            lines.Push(line)
    }
    start := 0, vatIncludedMode := false
    Loop, % lines.Length() - 5
    {
        i := A_Index, header := ""
        Loop, 6
            header .= RegExReplace(lines[i + A_Index - 1], "\s+", "") . "|"
        if (header = "품명|규격|수량|단가|금액|비고|" || header = "품명|규격|수량|단가|공급가액|비고|" || header = "항목|규격|수량|단가|금액|비고|")
        {
            start := i + 6
            break
        }
        if (header = "품목|규격|수량|단가|공급가액|세액|"
            && i + 6 <= lines.Length() && RegExReplace(lines[i + 6], "\s+", "") = "비고")
        {
            start := i + 7
            vatIncludedMode := true
            out.source := "PDF 견적서(품목/규격/공급가액/부가세 포함)"
            break
        }
    }
    if (!start)
        return out
    out.recognized := true
    pos := start
    while (pos <= lines.Length())
    {
        ; 빈 규격은 PDF 복사 시 생략됩니다.
        specMissing := pos + 1 <= lines.Length() && SSOK_Expense_Number(lines[pos + 1]) != ""
        qtyPos := pos + (specMissing ? 1 : 2)
        if (qtyPos + 2 > lines.Length())
        {
            out.error := "PDF 견적서의 품명·규격·수량·단가·금액을 확인해 주세요."
            return out
        }
        name := lines[pos], spec := specMissing ? "" : lines[pos + 1]
        qty := SSOK_Expense_Number(lines[qtyPos])
        price := SSOK_Expense_Number(RegExReplace(lines[qtyPos + 1], "^[\x{FFE6}\x{20A9}\x{005C}]\s*", ""))
        amount := SSOK_Expense_Number(RegExReplace(lines[qtyPos + 2], "^[\x{FFE6}\x{20A9}\x{005C}]\s*", ""))
        if (name = "-" || qty = "" || price = "" || amount = "" || qty <= 0
            || Abs(qty * price - amount) > 0.01)
        {
            out.error := "PDF 견적서의 " . (out.rows.Length() + 1) . "번 수량 × 단가와 금액을 확인해 주세요."
            return out
        }
        if (spec = "-")
            spec := ""
        if (vatIncludedMode)
        {
            taxPos := qtyPos + 3
            taxText := taxPos <= lines.Length() ? RegExReplace(lines[taxPos], "\s+", "") : ""
            if (taxText = "부가세" && taxPos + 1 <= lines.Length()
                && RegExReplace(lines[taxPos + 1], "\s+", "") = "포함")
                taxEnd := taxPos + 2
            else if (taxText = "부가세포함")
                taxEnd := taxPos + 1
            else
            {
                out.error := "PDF 견적서의 세액 칸에서 '부가세 포함'을 확인하지 못했습니다."
                return out
            }
        }
        out.rows.Push({name:name, spec:spec, qty:qty, price:price, amount:amount})
        out.total += amount
        pos := vatIncludedMode ? taxEnd : qtyPos + 3
        ; 비고는 입력 필드에 붙이지 않고, 괄호가 다음 줄에 닫히면 함께 건너뜁니다.
        if (pos <= lines.Length())
        {
            ; 바로 다음 품목이 시작하면 빈 비고로 처리합니다.
            nextQty := pos + 1 <= lines.Length() ? SSOK_Expense_Number(lines[pos + 1]) : ""
            if (nextQty = "")
                nextQty := pos + 2 <= lines.Length() ? SSOK_Expense_Number(lines[pos + 2]) : ""
            nextMoneyPos := pos + (pos + 1 <= lines.Length() && SSOK_Expense_Number(lines[pos + 1]) != "" ? 2 : 3)
            nextPrice := nextMoneyPos <= lines.Length() ? SSOK_Expense_Number(RegExReplace(lines[nextMoneyPos], "^[\x{FFE6}\x{20A9}\x{005C}]\s*", "")) : ""
            nextAmount := nextMoneyPos + 1 <= lines.Length() ? SSOK_Expense_Number(RegExReplace(lines[nextMoneyPos + 1], "^[\x{FFE6}\x{20A9}\x{005C}]\s*", "")) : ""
            if (!RegExMatch(lines[pos], "^(면세|과세|부가세)(?:\s|\(|$)") && nextQty != "" && nextQty > 0 && nextPrice != "" && nextAmount != "" && Abs(nextQty * nextPrice - nextAmount) <= 0.01)
                continue
            remark := lines[pos]
            pos++
            while (InStr(remark, "(") && !InStr(remark, ")") && pos <= lines.Length())
            {
                remark .= " " . lines[pos]
                pos++
            }
        }
    }
    if (!out.rows.Length())
        out.error := "PDF 견적서에서 품목을 찾지 못했습니다."
    return out
}

SSOK_Expense_ParseNumberedVatPdf(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "PDF 견적서(공급가액 + 세액)"
    lines := []
    for _, raw in StrSplit(StrReplace(text, "`r"), "`n")
    {
        line := Trim(raw, " `t" . Chr(160))
        if (line != "")
            lines.Push(line)
    }
    start := 0
    Loop, % lines.Length() - 7
    {
        i := A_Index, header := ""
        Loop, 8
            header .= RegExReplace(lines[i + A_Index - 1], "\s+", "") . "|"
        if (header = "번호|제품명|규격및단위|수량|공급단가|공급가액|세액|비고|")
        {
            start := i + 8
            break
        }
    }
    if (!start)
        return out
    out.recognized := true
    pos := start, expected := 1
    while (pos <= lines.Length())
    {
        if (lines[pos] != expected . "" || pos + 6 > lines.Length())
        {
            out.error := "PDF 견적서의 " . expected . "번 번호·품목·공급가액·세액을 확인해 주세요."
            return out
        }
        name := RegExReplace(lines[pos + 1], "[ `t]+", " ")
        spec := lines[pos + 2]
        qty := SSOK_Expense_Number(lines[pos + 3])
        price := SSOK_Expense_Number(lines[pos + 4])
        supply := SSOK_Expense_Number(lines[pos + 5])
        vat := SSOK_Expense_Number(lines[pos + 6])
        if (name = "-" || qty = "" || qty <= 0 || price = "" || supply = "" || vat = "")
        {
            out.error := "PDF 견적서의 " . expected . "번 수량·단가·공급가액·세액을 확인해 주세요."
            return out
        }
        amount := supply + vat
        ; 공급단가가 세금 포함인 양식인지 산술로 확인합니다.
        if (Abs(price * qty - amount) > 0.01)
        {
            out.error := "PDF 견적서의 " . expected . "번 단가 × 수량이 공급가액 + 세액과 일치하지 않습니다."
            return out
        }
        if (spec = "-")
            spec := ""
        out.rows.Push({name:name, spec:spec, qty:qty, price:price, amount:amount})
        out.total += amount
        pos += 7
        expected++
        ; 비고가 생략되거나 여러 줄로 복사되어도 다음 번호에서 멈춥니다.
        while (pos <= lines.Length() && !RegExMatch(lines[pos], "^\d+$"))
            pos++
    }
    if (!out.rows.Length())
        out.error := "PDF 견적서에서 품목을 찾지 못했습니다."
    return out
}

SSOK_Expense_ParseGenericTable(text)
{
    result := SSOK_Expense_ParseNumberedVatPdf(text)
    if IsObject(result) && result.recognized
        return result

    result := SSOK_Expense_ParseExperiencePdf(text)
    if IsObject(result) && result.recognized
        return result

    result := SSOK_Expense_ParseCraftPdf(text)
    if IsObject(result) && result.recognized
        return result

    result := SSOK_Expense_ParseBookPdf(text)
    if IsObject(result) && result.recognized
        return result

    ; 0순위: S2B 웹복사 견적/물품 표
    result := SSOK_Expense_ParseS2BPaste(text)
    if IsObject(result) && (result.rows.Length() || result.recognized)
        return result

    ; 1순위: YES24 웹 견적서 붙여넣기 표
    ; 번호 / 내용 / 규격 / 수량 / 예상단가 / 예상금액(참고용)
    result := SSOK_Expense_ParseYes24Paste(text)
    if IsObject(result) && (result.rows.Length() || result.recognized)
        return result

    ; 1순위: Excel/스프레드시트 표
    result := SSOK_Expense_ParseExcelTable(text)
    if IsObject(result) && (result.rows.Length() || result.recognized)
        return result

    ; 2순위: PDF - 번호/규격/수량/단위/단가/금액이 한 줄로 붙는 양식
    result := SSOK_Expense_ParsePdfQtyUnitPriceAmount(text)
    if IsObject(result) && (result.rows.Length() || result.error != "")
        return result

    ; 3순위: PDF - No/품목명/규격/단위/총수량/단가/금액/비고 양식
    result := SSOK_Expense_ParsePdfMaintenanceMixed(text)
    if IsObject(result) && (result.rows.Length() || result.error != "")
        return result

    ; 4순위: PDF에서 한 품목 전체가 한 줄로 복사되는 형태
    result := SSOK_Expense_ParseGenericPdfCompact(text)
    if IsObject(result) && result.rows.Length()
        return result

    ; 5순위: 기존 탭/웹 표
    result := SSOK_Expense_ParseGenericTabbed(text)
    if IsObject(result) && result.rows.Length()
        return result

    ; 6순위: PDF에서 셀 하나가 한 줄씩 내려오는 형태
    result := SSOK_Expense_ParseGenericVertical(text)
    if IsObject(result) && result.rows.Length()
        return result

    out := SSOK_Expense_NewGenericResult()
    out.error := "견적서의 품명, 수량, 단가, 금액이 없습니다. `n견적서 표를 먼저 범위(Block) 지정한 후 품의(win+1)을 눌러주세요."
    return out
}


; ============================================================================
; PDF 추가 양식 1
;   번호 / (품명) / 규격 / 수량 / 단위 / 단가 / 금액
;
; PDF에서 셀 경계가 사라져 아래처럼 한 줄로 붙어 복사되는 경우를 처리합니다.
;   1린스R(세척기린스) 18.7L 2통62,000 124,000
;   2일회용마스크/유한실끈형/50매5곽9,900 49,500
;
; 행의 오른쪽 끝 "수량 + 단위 + 단가 + 금액"을 기준으로 품목을 분리하므로
; 규격 안의 숫자(50매, 5개입 등)를 수량으로 오인하지 않도록 합니다.
; ============================================================================
SSOK_Expense_ParsePdfQtyUnitPriceAmount(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "PDF 견적서(수량/단위/단가/금액 자동인식)"

    flat := StrReplace(text, "`r", " ")
    flat := StrReplace(flat, "`n", " ")
    flat := StrReplace(flat, Chr(160), " ")
    flat := StrReplace(flat, "　", " ")
    flat := RegExReplace(flat, "[ `t]+", " ")
    flat := Trim(flat)

    ; 이 전용 양식의 머리글이 아니면 기존 파서로 넘깁니다.
    if !RegExMatch(flat, "i)번호\s*(?:품\s*명\s*)?규격\s*수량\s*단위\s*단가\s*금액", h)
        return out

    headerPos := RegExMatch(flat, "i)번호\s*(?:품\s*명\s*)?규격\s*수량\s*단위\s*단가\s*금액", h)
    if (!headerPos)
        return out

    data := LTrim(SubStr(flat, headerPos + StrLen(h)))
    expected := 1
    unitPat := "(?:통|곽|박스|BOX|묶음|켤레|개|대|식|세트|SET|EA|병|권|매)"

    while (data != "")
    {
        ; 번호 + 품명/규격 + 수량 + 단위 + 단가 + 금액
        ; 단위와 단가는 PDF에서 붙어서 복사될 수 있으므로 사이 공백은 선택사항입니다.
        pat := "is)^\s*" . expected . "\s*(.+?)\s*(\d+(?:\.\d+)?)\s*(" . unitPat . ")\s*([\d,]+)\s+([\d,]+)"
        if !RegExMatch(data, pat, m)
        {
            if (expected = 1)
                return SSOK_Expense_NewGenericResult()

            ; PDF 표의 마지막 빈 행(예: "20- 884,300")은 실제 품목이 아닙니다.
            ; 이 경우 앞 번호까지 정상 품목으로 인정하고 여기서 종료합니다.
            if RegExMatch(data, "^\s*" . expected . "\s*-\s*(?:[\d,]+\s*)?$")
                break

            ; 다음 번호가 보이는데 행을 못 읽었다면 일부만 입력하지 않고 중단합니다.
            if RegExMatch(data, "^\s*" . expected . "\s*[^\d\s,]")
                out.error := "PDF 견적서의 " . expected . "번 품목에서 수량·단위·단가·금액을 읽지 못했습니다."
            break
        }

        descriptor := Trim(m1)
        qty := SSOK_Expense_Number(m2)
        unitPrice := SSOK_Expense_Number(m4)
        finalAmount := SSOK_Expense_Number(m5)

        if (descriptor = "" || qty = "" || qty <= 0 || unitPrice = "" || finalAmount = "" || finalAmount < 0)
        {
            out.error := "PDF 견적서의 " . expected . "번 품목을 정확히 읽지 못했습니다."
            return out
        }

        ; 단가×수량과 금액이 맞지 않으면 잘못된 숫자를 수량으로 잡은 것이므로 중단합니다.
        if (Round(unitPrice * qty) != Round(finalAmount))
        {
            out.error := "PDF 견적서의 " . expected . "번 품목 금액 검증에 실패했습니다."
            return out
        }

        SSOK_Expense_SplitPdfNameSpec(descriptor, name, spec)
        if (name = "")
            name := descriptor

        ; 원본 단가를 그대로 사용합니다. 금액은 원본 금액으로 보존합니다.
        out.rows.Push({name:name, spec:spec, qty:qty, amount:finalAmount, price:unitPrice})
        out.total += finalAmount

        data := LTrim(SubStr(data, StrLen(m) + 1))
        expected++
    }

    if (!out.rows.Length())
        return SSOK_Expense_NewGenericResult()

    return out
}


; ============================================================================
; PDF 추가 양식 2
;   No / 품목명 / 규격 / 단위 / 총수량 / 단가 / 금액 / 비고
;
; 일부 PDF는 복사 순서가 시각적인 열 순서와 달라져 첫 행의 일부가
; 머리글 "단가/금액/비고" 앞뒤로 갈라지는 경우가 있습니다.
; 정상 행 순서와 이 섞인 순서를 모두 처리합니다.
; ============================================================================
SSOK_Expense_ParsePdfMaintenanceMixed(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "PDF 견적서(No/품목명/규격/총수량 자동인식)"

    flat := StrReplace(text, "`r", " ")
    flat := StrReplace(flat, "`n", " ")
    flat := StrReplace(flat, Chr(160), " ")
    flat := StrReplace(flat, "　", " ")
    flat := RegExReplace(flat, "[ `t]+", " ")
    flat := Trim(flat)

    compact := RegExReplace(flat, "\s+", "")
    if (!RegExMatch(compact, "i)No품목명규격단위총수량")
        || !RegExMatch(compact, "i)단가금액비고"))
        return out

    unitPat := "(?:통|곽|박스|BOX|묶음|켤레|개|대|식|세트|SET|EA|병|권|매)"

    ; --------------------------------------------------------
    ; A. 머리글 뒤에 각 행이 정상 순서로 이어지는 경우
    ; --------------------------------------------------------
    headerPos := RegExMatch(flat, "i)No\s*품\s*목명\s*규격\s*단위\s*총\s*수량\s*단가\s*금액\s*비\s*고", fullHeader)
    if (headerPos)
    {
        data := LTrim(SubStr(flat, headerPos + StrLen(fullHeader)))
        expected := 1

        while (data != "")
        {
            nextNo := expected + 1
            pat := "is)^\s*" . expected . "\s*(.+?)\s+(" . unitPat . ")\s+(\d+(?:\.\d+)?)\s+([\d,]+)\s+([\d,]+)(?:\s+(.*?))?(?=\s*" . nextNo . "\s*[^\d\s,]|\s*$)"
            if !RegExMatch(data, pat, m)
                break

            descriptor := Trim(m1)
            qty := SSOK_Expense_Number(m3)
            unitPrice := SSOK_Expense_Number(m4)
            finalAmount := SSOK_Expense_Number(m5)

            if (descriptor = "" || qty = "" || qty <= 0 || unitPrice = "" || finalAmount = "")
                break

            SSOK_Expense_SplitPdfNameSpec(descriptor, name, spec)
            if (name = "")
                name := descriptor

            out.rows.Push({name:name, spec:spec, qty:qty, amount:finalAmount, price:unitPrice})
            out.total += finalAmount

            data := LTrim(SubStr(data, StrLen(m) + 1))
            expected++
        }

        if (out.rows.Length())
            return out
    }

    ; --------------------------------------------------------
    ; B. 실제 확인된 PDF 복사 순서:
    ;   No/품목명/규격/단위/총수량
    ;   1번 품목명/규격
    ;   단가/금액/비고
    ;   1번 단위/수량
    ;   2번 품목명/규격
    ;   1번 단가/금액/비고
    ;   2번 단위/수량/단가/금액/비고
    ; --------------------------------------------------------
    header2Pos := RegExMatch(flat, "i)단가\s*금액\s*비\s*고", header2)
    if (!header2Pos)
        return SSOK_Expense_NewGenericResult()

    left := Trim(SubStr(flat, 1, header2Pos - 1))
    right := LTrim(SubStr(flat, header2Pos + StrLen(header2)))

    if !RegExMatch(left, "is)총\s*수량\s*1\s*(.+?)\s+(\S+)\s*$", a)
        return SSOK_Expense_NewGenericResult()

    ; 현재 확인된 이 PDF 배치에서는 2개 품목의 좌/우 열이 위 순서로 섞여 들어옵니다.
    pat2 := "is)^\s*(" . unitPat . ")\s+(\d+(?:\.\d+)?)\s+2\s*(.+?)\s+(\S+)\s+([\d,]+)\s+([\d,]+)\s+(.*?)\s+(" . unitPat . ")\s+(\d+(?:\.\d+)?)\s+([\d,]+)\s+([\d,]+)\s*(.*)$"
    if !RegExMatch(right, pat2, b)
        return SSOK_Expense_NewGenericResult()

    name1 := Trim(a1)
    spec1 := Trim(a2)
    qty1 := SSOK_Expense_Number(b2)
    unitPrice1 := SSOK_Expense_Number(b5)
    amount1 := SSOK_Expense_Number(b6)

    name2 := Trim(b3)
    spec2 := Trim(b4)
    qty2 := SSOK_Expense_Number(b9)
    unitPrice2 := SSOK_Expense_Number(b10)
    amount2 := SSOK_Expense_Number(b11)

    if (name1 = "" || name2 = "" || qty1 <= 0 || qty2 <= 0
        || unitPrice1 = "" || unitPrice2 = "" || amount1 = "" || amount2 = "")
    {
        out.error := "PDF 견적서의 품목명·수량·단가·금액을 정확히 읽지 못했습니다."
        return out
    }

    out.rows.Push({name:name1, spec:spec1, qty:qty1, amount:amount1, price:unitPrice1})
    out.rows.Push({name:name2, spec:spec2, qty:qty2, amount:amount2, price:unitPrice2})
    out.total := amount1 + amount2

    return out
}


; 품명과 규격이 붙어서 복사된 PDF용 보조 분리기입니다.
; 확실히 구분되는 경우만 규격으로 떼고, 애매하면 전체를 품명으로 보존합니다.
SSOK_Expense_SplitPdfNameSpec(descriptor, ByRef name, ByRef spec)
{
    descriptor := Trim(RegExReplace(descriptor, "[ `t]+", " "))
    name := descriptor
    spec := ""

    if (descriptor = "")
        return

    ; 예: 물티슈100매/캡형/10개입, 투명비닐봉투50L*70매입
    if RegExMatch(descriptor, "i)^([가-힣A-Za-z()]+?)(\d.*(?:매|개|입|L|ml|mL|cm|mm|\*).*)$", m)
    {
        name := Trim(m1)
        spec := Trim(m2)
        return
    }

    ; 예: 일회용마스크/유한실끈형/50매, 청수세미/3M 5개입
    slashPos := InStr(descriptor, "/")
    spacePos := InStr(descriptor, " ")
    if (slashPos > 1 && (spacePos = 0 || slashPos < spacePos))
    {
        name := Trim(SubStr(descriptor, 1, slashPos - 1))
        spec := Trim(SubStr(descriptor, slashPos + 1))
        return
    }

    ; 예: 린스R(세척기린스) 18.7L, 고무장갑(태화) L/분홍
    if RegExMatch(descriptor, "^(.+?)\s+((?:\d|[A-Za-z]).*)$", m)
    {
        name := Trim(m1)
        spec := Trim(m2)
    }
}


; ============================================================================
; PDF 압축형 표 파서
;
; PDF에서 범위 지정 복사 시 셀마다 줄바꿈되지 않고 다음처럼 한 행으로
; 합쳐지는 경우를 처리합니다.
;
; 형식 A
; 1 Service Package(통합전해조) 1 500,000 50,000 550,000
;   = 번호 / 품명 / 수량 / 금액 / VAT / 합계
;
; 형식 B
; 1 마술사 EA 16 13,000 189,091 18,909 208,000
;   = 번호 / 품목·규격 / 단위 / 수량 / 단가 / 공급가 / 세액 / 합계
;
; 두 형식 모두 K-에듀파인 예상단가는 VAT 포함 최종 "합계 ÷ 수량"을
; 기준으로 만듭니다.
; ============================================================================
SSOK_Expense_ParseGenericPdfCompact(text)
{
    out := SSOK_Expense_NewGenericResult()
    out.source := "PDF 견적서(행 자동인식)"

    cleanText := StrReplace(text, "`r")
    flatHeader := RegExReplace(cleanText, "[\s/·ㆍ_\-().]+", "")

    mode := 0

    ; 형식 A: 품명 / 수량 / 금액 / 부가세 / 합계
    if ((InStr(cleanText, "부가세") || InStr(cleanText, "VAT"))
        && (InStr(cleanText, "합계") || InStr(cleanText, "Total"))
        && (InStr(cleanText, "금액") || InStr(cleanText, "Amount")))
    {
        mode := 1
    }
    ; 형식 B: 품목·규격 / 단위 / 수량 / 단가 / 공급가 / 세액 / 합계
    else if (InStr(flatHeader, "품목규격")
        && InStr(flatHeader, "단위")
        && InStr(flatHeader, "수량")
        && InStr(flatHeader, "단가")
        && InStr(flatHeader, "공급가")
        && InStr(flatHeader, "세액")
        && InStr(flatHeader, "합계"))
    {
        mode := 2
    }

    if (!mode)
        return out

    expected := 1
    started := false

    for _, rawLine in StrSplit(cleanText, "`n")
    {
        line := Trim(rawLine, " `t" . Chr(160))
        if (line = "")
            continue

        ; 여러 종류의 특수 공백을 일반 공백으로 정리
        line := StrReplace(line, Chr(160), " ")
        line := StrReplace(line, "　", " ")
        line := RegExReplace(line, "[ `t]+", " ")
        line := Trim(line)

        matched := false

        if (mode = 1)
        {
            ; 번호 + 품명 + 수량 + 금액 + VAT + 합계
            if RegExMatch(line, "^(\d+)\s+(.+?)\s+(\d+(?:\.\d+)?)\s+([\d,]+)\s+([\d,]+)\s+([\d,]+)\s*$", m)
            {
                rowNo := m1 + 0
                name := Trim(m2)
                qty := SSOK_Expense_Number(m3)
                finalAmount := SSOK_Expense_Number(m6)
                matched := true
            }
        }
        else if (mode = 2)
        {
            ; 번호 + 품목·규격 + 단위 + 수량 + 단가 + 공급가 + 세액 + 합계
            if RegExMatch(line, "^(\d+)\s+(.+?)\s+(\S+)\s+(\d+(?:\.\d+)?)\s+([\d,]+)\s+([\d,]+)\s+([\d,]+)\s+([\d,]+)\s*$", m)
            {
                rowNo := m1 + 0
                name := Trim(m2)
                qty := SSOK_Expense_Number(m4)
                finalAmount := SSOK_Expense_Number(m8)
                matched := true
            }
        }

        if (!matched)
            continue

        ; 1번부터 실제 품목 시작
        if (!started)
        {
            if (rowNo != 1)
                continue

            started := true
        }

        if (rowNo != expected)
        {
            out.error := "PDF 견적서의 품목 번호가 1번부터 연속되지 않습니다.`n예상 번호: " . expected . "`n인식 번호: " . rowNo
            return out
        }

        if (name = "" || qty = "" || qty <= 0 || finalAmount = "" || finalAmount < 0)
        {
            out.error := "PDF 견적서의 " . rowNo . "번 품목에서 품명·수량·합계를 정확히 읽지 못했습니다."
            return out
        }

        price := SSOK_Expense_CalcExpectedPrice(finalAmount, qty, out)

        out.rows.Push({name:name, spec:"", qty:qty, amount:finalAmount, price:price})
        out.total += finalAmount
        expected++
    }

    if (!out.rows.Length())
        return SSOK_Expense_NewGenericResult()

    return out
}



; ============================================================================
; S2B 웹복사 견적/물품 표 전용 파서
;
; 웹에서 복사한 S2B 표는 HTML의 rowspan/colspan 때문에 한 품목이
; 여러 개의 Markdown 표/행으로 분리되어 들어올 수 있습니다.
;
; 인식 기준
;   물품명(첫 번째 fnGoodsInfo 링크) -> 품명
;   모델명(같은 줄 <br> 뒤 두 번째 링크) -> 규격
;   제시금액 -> 단가
;   총제시금액 -> 금액
;   수량 -> 웹복사에서 값이 없으면 총제시금액 / 제시금액으로 복원
;
; 요청자/유효기간/배송비/공급업체/수의시담은 품목 입력에서 제외합니다.
; ============================================================================
; ============================================================================
; S2B 웹복사 전용 파서
;
; 핵심 원칙
; 1) 품목은 fnGoodsInfo의 "상품 ID" 단위로 묶습니다.
;    - 모델명이 없으면 링크 1개: 품명만 사용
;    - 모델명이 있으면 같은 상품 ID 링크 2개: 첫 링크=품명, 둘째=규격
; 2) 금액 행은 열 위치 기준으로 읽습니다.
;    날짜 다음 칸 = 수량, 그 다음 = 제시금액, 그 다음 = 총제시금액
; 3) 수량이 비어 있으면 총제시금액 / 제시금액으로만 복원합니다.
;    배송비 등 뒤쪽 숫자는 수량/단가로 사용하지 않습니다.
; ============================================================================
SSOK_Expense_ParseS2BPaste(text)
{
    global SSOK_ExpenseCopiedHtml

    out := {rows: [], source: "S2B 웹복사", total: 0, shipping: 0, quoteTotal: 0, grandTotal: 0, fractional: false, error: "", recognized: false}

    compact := RegExReplace(text, "[\s" . Chr(160) . "　|/·ㆍ_\-().]+", "")

    if !(InStr(compact, "S2B")
        && InStr(compact, "물품용역명모델명")
        && InStr(compact, "제시금액"))
        return out

    out.recognized := true

    ; 각 방식은 독립적으로 끝까지 읽고, 가장 많은 품목을 읽은 결과를 사용합니다.
    best := {rows: [], total: 0}

    md := {rows: [], total: 0}
    SSOK_Expense_S2B_ParseMarkdown(text, md)
    if (md.rows.Length() > best.rows.Length())
        best := md

    plain := {rows: [], total: 0}
    SSOK_Expense_S2B_ParsePlain(text, plain)
    if (plain.rows.Length() > best.rows.Length())
        best := plain

    ; 행/열 구조가 깨진 실제 브라우저 Clipboard용 토큰 스트림 파서
    token := {rows: [], total: 0}
    SSOK_Expense_S2B_ParseTokenStream(text, token)
    if (token.rows.Length() > best.rows.Length())
        best := token

    if (SSOK_ExpenseCopiedHtml != "")
    {
        html := {rows: [], total: 0}
        SSOK_Expense_S2B_ParseHtml(SSOK_ExpenseCopiedHtml, html)
        if (html.rows.Length() > best.rows.Length())
            best := html
    }

    out.rows := best.rows
    out.total := best.total

    SSOK_Expense_Log("s2b-scan md=" . md.rows.Length()
        . " plain=" . plain.rows.Length()
        . " token=" . token.rows.Length()
        . " html=" . (IsObject(html) ? html.rows.Length() : 0)
        . " tabs=" . (InStr(text, "`t") ? 1 : 0)
        . " textLen=" . StrLen(text)
        . " htmlLen=" . StrLen(SSOK_ExpenseCopiedHtml))

    if (!out.rows.Length())
    {
        out.error := "S2B 표는 확인했지만 품목을 읽지 못했습니다.`n물품(용역)명/모델명과 수량·제시금액이 포함되도록 표를 복사해 주세요."
        return out
    }

    SSOK_Expense_Log("s2b-items-ok rows=" . out.rows.Length())
    return out
}

; ------------------------------------------------------------
; Markdown 형식
; 한 상품 줄 안에서 같은 상품 ID의 fnGoodsInfo 링크를 묶습니다.
; ------------------------------------------------------------
SSOK_Expense_S2B_ParseMarkdown(text, out)
{
    groups := []
    lines := StrSplit(text, "`n")

    for lineNo, rawLine in lines
    {
        line := Trim(rawLine, " `t`r" . Chr(160))
        if (!InStr(line, "fnGoodsInfo"))
        {
            ; 상품 링크 없이 품명<br>모델명만 복사된 S2B 분리 표입니다.
            if (!RegExMatch(line, "i)^\s*\|\s*([^|]+)<br\s*/?>\s*([^|]+)\|\s*\|\s*$", product))
                continue
            name := SSOK_Expense_S2B_CleanCell(product1)
            spec := SSOK_Expense_S2B_CleanCell(product2)
            if (!SSOK_Expense_S2B_IsProductText(name))
                continue
            groups.Push({line:lineNo, id:"", name:name, spec:spec})
            continue
        }

        links := []
        pos := 1

        ; javascript\:fnGoodsInfo / javascript:fnGoodsInfo 둘 다 허용
        while (pos := RegExMatch(line, "\[([^\]]+)\]\((?:<)?javascript\\?:fnGoodsInfo\('([0-9]+)'", m, pos))
        {
            label := Trim(m1, " `t`r`n" . Chr(160))
            id := m2

            if (label != "" && id != "")
                links.Push({id:id, text:label})

            pos += Max(1, StrLen(m))
        }

        if (!links.Length())
            continue

        ; 한 품목 줄의 첫 링크는 품명.
        ; 두 번째 링크가 있고 상품 ID가 같을 때만 규격으로 사용합니다.
        group := {line:lineNo, id:links[1].id, name:links[1].text, spec:""}

        if (links.Length() >= 2 && links[2].id = group.id)
            group.spec := links[2].text

        groups.Push(group)
    }

    if (!groups.Length())
        return false

    for gi, g in groups
    {
        nextLine := (gi < groups.Length()) ? groups[gi + 1].line : lines.Length() + 1

        Loop, % nextLine - g.line - 1
        {
            lineNo := g.line + A_Index
            line := lines[lineNo]

            if !RegExMatch(line, "\b\d{4}-\d{2}-\d{2}\b")
                continue

            if (SSOK_Expense_S2B_ParseMarkdownAmountRow(line, qty, unitPrice, amount))
            {
                out.rows.Push({name:g.name, spec:g.spec, qty:qty, amount:amount, price:unitPrice})
                out.total += amount
                break
            }
        }
    }

    return out.rows.Length() > 0
}

SSOK_Expense_S2B_ParseMarkdownAmountRow(line, ByRef qty, ByRef unitPrice, ByRef amount)
{
    qty := ""
    unitPrice := ""
    amount := ""

    cells := StrSplit(line, "|")
    datePos := 0

    for ci, rawCell in cells
    {
        cell := SSOK_Expense_S2B_CleanCell(rawCell)
        if RegExMatch(cell, "^\d{4}-\d{2}-\d{2}$")
        {
            datePos := ci
            break
        }
    }

    if (!datePos)
        return false

    nums := []

    ; 날짜 뒤에서 링크/업체명이 나오기 전의 앞쪽 숫자만 수집합니다.
    Loop, % cells.Length() - datePos
    {
        ci := datePos + A_Index
        raw := cells[ci]
        cell := SSOK_Expense_S2B_CleanCell(raw)

        if (InStr(raw, "javascript") || InStr(raw, "http")
            || InStr(raw, "[image]") || InStr(raw, "fnSupplyInfo")
            || InStr(raw, "fnBagain"))
            break

        n := SSOK_Expense_S2B_Number(cell)
        if (n != "")
        {
            nums.Push(n)
            if (nums.Length() >= 3)
                break
        }
    }

    return SSOK_Expense_S2B_ResolveLeadingNumbers(nums, qty, unitPrice, amount)
}

; ------------------------------------------------------------
; 일반 텍스트/탭 클립보드
; S2B 행을 만나면 새 품목 시작으로 보고 그 다음 품명/규격을 수집합니다.
; ------------------------------------------------------------
SSOK_Expense_S2B_ParsePlain(text, out)
{
    table := SSOK_Expense_ExcelBuildRows(text)
    if !IsObject(table) || !table.Length()
        return false

    active := false
    pendingName := ""
    pendingSpec := ""

    for _, row in table
    {
        if !IsObject(row)
            continue

        hasS2B := false
        datePos := 0

        for ci, rawCell in row
        {
            cell := SSOK_Expense_S2B_CleanCell(rawCell)

            if (cell = "S2B")
                hasS2B := true

            if RegExMatch(cell, "^\d{4}-\d{2}-\d{2}$")
                datePos := ci
        }

        ; 요청자/S2B/이미지 행은 품목 데이터가 아니며 다음 품목의 시작점입니다.
        if (hasS2B)
        {
            active := true
            pendingName := ""
            pendingSpec := ""
            continue
        }

        if (!active)
            continue

        if (datePos)
        {
            if (pendingName != "")
            {
                nums := []
                Loop, % row.Length() - datePos
                {
                    ci2 := datePos + A_Index
                    raw2 := row[ci2]
                    cell2 := SSOK_Expense_S2B_CleanCell(raw2)

                    if (InStr(raw2, "javascript") || InStr(raw2, "http")
                        || InStr(raw2, "image") || InStr(raw2, "fnSupplyInfo")
                        || InStr(raw2, "fnBagain"))
                        break

                    n2 := SSOK_Expense_S2B_Number(cell2)
                    if (n2 != "")
                    {
                        nums.Push(n2)
                        if (nums.Length() >= 3)
                            break
                    }
                }

                if (SSOK_Expense_S2B_ResolveLeadingNumbers(nums, qty, unitPrice, amount))
                {
                    out.rows.Push({name:pendingName, spec:pendingSpec, qty:qty, amount:amount, price:unitPrice})
                    out.total += amount
                }
            }

            active := false
            pendingName := ""
            pendingSpec := ""
            continue
        }

        ; S2B 시작행 다음부터 날짜행 전까지 보이는 텍스트 중
        ; 첫 번째를 품명, 두 번째를 규격으로 사용합니다.
        for _, rawCell in row
        {
            cell := SSOK_Expense_S2B_CleanCell(rawCell)

            if !SSOK_Expense_S2B_IsProductText(cell)
                continue

            if (pendingName = "")
                pendingName := cell
            else if (pendingSpec = "" && cell != pendingName)
                pendingSpec := cell
        }
    }

    return out.rows.Length() > 0
}

; ------------------------------------------------------------
; CF_HTML 클립보드
; fnGoodsInfo 링크를 상품 ID로 그룹화합니다.
; 모델명이 없는 품목도 1개의 링크만으로 정상 품목 처리합니다.
; ------------------------------------------------------------
SSOK_Expense_S2B_ParseTokenStream(text, out)
{
    ; 탭/줄바꿈을 모두 동일한 토큰 경계로 봅니다.
    normalized := StrReplace(text, "`r`n", "`n")
    normalized := StrReplace(normalized, "`r", "`n")
    normalized := StrReplace(normalized, "`t", "`n")

    tokens := []
    for _, raw in StrSplit(normalized, "`n")
    {
        t := SSOK_Expense_S2B_CleanCell(raw)
        if (t != "")
            tokens.Push(t)
    }

    if (!tokens.Length())
        return false

    active := false
    skipRequester := false
    name := ""
    spec := ""
    i := 1

    while (i <= tokens.Length())
    {
        tok := tokens[i]
        compact := RegExReplace(tok, "[\s" . Chr(160) . "　|]", "")

        ; S2B 표의 새 품목 시작
        if (compact = "S2B")
        {
            active := true
            skipRequester := true
            name := ""
            spec := ""
            i++
            continue
        }

        if (!active)
        {
            i++
            continue
        }

        ; 날짜를 만나면 그 뒤 앞쪽 숫자들로 수량/단가/총액을 확정
        if RegExMatch(tok, "^\d{4}-\d{2}-\d{2}$")
        {
            nums := []
            j := i + 1

            while (j <= tokens.Length() && nums.Length() < 3)
            {
                t2 := tokens[j]
                c2 := RegExReplace(t2, "[\s" . Chr(160) . "　]", "")

                if (c2 = "S2B" || c2 = "Y" || c2 = "N")
                    break

                if (InStr(t2, "javascript") || InStr(t2, "http")
                    || InStr(t2, "image") || InStr(t2, "fnSupplyInfo")
                    || InStr(t2, "fnBagain"))
                    break

                n := SSOK_Expense_S2B_Number(t2)
                if (n != "")
                    nums.Push(n)
                else if (nums.Length() >= 2)
                    break

                j++
            }

            if (name != "" && SSOK_Expense_S2B_ResolveLeadingNumbers(nums, qty, unitPrice, amount))
            {
                out.rows.Push({name:name, spec:spec, qty:qty, amount:amount, price:unitPrice})
                out.total += amount
            }

            active := false
            name := ""
            spec := ""
            i := j
            continue
        }

        ; 첫 번째 텍스트는 요청자이므로 건너뜁니다.
        if (skipRequester)
        {
            if (SSOK_Expense_S2B_IsProductText(tok))
            {
                skipRequester := false
                i++
                continue
            }
        }
        else if (SSOK_Expense_S2B_IsProductText(tok))
        {
            if (name = "")
                name := SSOK_Expense_S2B_ExtractVisibleLabel(tok)
            else if (spec = "")
            {
                candidate := SSOK_Expense_S2B_ExtractVisibleLabel(tok)
                if (candidate != "" && candidate != name)
                    spec := candidate
            }
        }

        i++
    }

    return out.rows.Length() > 0
}

SSOK_Expense_S2B_ExtractVisibleLabel(s)
{
    ; Markdown 링크면 [] 안의 보이는 글자만 사용
    if RegExMatch(s, "^\[([^\]]+)\]", m)
        return Trim(m1)

    ; <br> 뒤 모델명이 함께 붙은 경우 2개로 나누는 것은 Plain 파서가 처리하며,
    ; 여기서는 전체 보이는 문자열을 품명 후보로 둡니다.
    return Trim(s)
}

SSOK_Expense_S2B_ResolveLeadingNumbers(nums, ByRef qty, ByRef unitPrice, ByRef amount)
{
    qty := ""
    unitPrice := ""
    amount := ""

    count := nums.Length()
    if (count < 2)
        return false

    a := nums[1]
    b := nums[2]

    ; 수량이 실제로 복사된 경우:
    ; 예) 8, 21,000, 168,000  => 8 × 21,000 = 168,000
    if (count >= 3)
    {
        c := nums[3]

        if (a >= 1 && a = Round(a) && a <= 9999
            && b > 0 && c > 0
            && Abs((a * b) - c) < 0.000001)
        {
            qty := Round(a)
            unitPrice := b
            amount := c
            return true
        }
    }

    ; S2B 웹복사에서 수량 칸이 빈 경우:
    ; 앞의 두 숫자가 제시금액 / 총제시금액입니다.
    ; 뒤의 세 번째 숫자가 배송비여도 무시합니다.
    if (a > 0 && b > 0)
    {
        ratio := b / a
        inferred := Round(ratio)

        if (inferred >= 1 && Abs(ratio - inferred) < 0.000001)
        {
            qty := inferred
            unitPrice := a
            amount := b
            return true
        }
    }

    return false
}

SSOK_Expense_S2B_ParseHtml(html, out)
{
    if (html = "")
        return false

    anchors := []
    pos := 1

    while (pos := RegExMatch(html, "is)<a\b([^>]*)>(.*?)</a>", m, pos))
    {
        attrs := m1
        body := m2

        if InStr(attrs, "fnGoodsInfo")
        {
            id := ""
            if RegExMatch(attrs, "([0-9]{10,})", im)
                id := im1

            label := SSOK_Expense_S2B_HtmlText(body)

            if (id != "" && label != "")
                anchors.Push({id:id, text:label, pos:pos, len:StrLen(m)})
        }

        pos += Max(1, StrLen(m))
    }

    if (!anchors.Length())
        return false

    groups := []
    current := ""

    for _, a in anchors
    {
        if !IsObject(current) || current.id != a.id
        {
            if IsObject(current)
                groups.Push(current)

            current := {id:a.id, name:a.text, spec:"", pos:a.pos, endPos:a.pos + a.len}
        }
        else
        {
            if (current.spec = "" && a.text != current.name)
                current.spec := a.text
            current.endPos := a.pos + a.len
        }
    }

    if IsObject(current)
        groups.Push(current)

    for gi, g in groups
    {
        segStart := g.endPos

        if (gi < groups.Length())
            segLen := groups[gi + 1].pos - segStart
        else
            segLen := StrLen(html) - segStart + 1

        if (segLen < 0)
            segLen := 0

        segment := SubStr(html, segStart, segLen)

        if (SSOK_Expense_S2B_ParseHtmlAmountRow(segment, qty, unitPrice, amount))
        {
            out.rows.Push({name:g.name, spec:g.spec, qty:qty, amount:amount, price:unitPrice})
            out.total += amount
        }
    }

    return out.rows.Length() > 0
}

SSOK_Expense_S2B_ParseHtmlAmountRow(segment, ByRef qty, ByRef unitPrice, ByRef amount)
{
    qty := ""
    unitPrice := ""
    amount := ""

    ; 태그/URL/자바스크립트 속성을 제거한 "화면에 보이는 글자"만 사용합니다.
    visible := SSOK_Expense_S2B_HtmlText(segment)

    datePos := RegExMatch(visible, "\b\d{4}-\d{2}-\d{2}\b", dm)
    if (!datePos)
        return false

    tail := SubStr(visible, datePos + StrLen(dm))
    nums := []
    pos := 1

    ; 날짜 뒤에서 처음 나타나는 숫자 최대 3개만 사용합니다.
    ; 이후 공급업체명/기타 숫자는 보지 않습니다.
    while (pos := RegExMatch(tail, "(?<![\d,])(\d[\d,]*(?:\.\d+)?)(?![\d,])", nm, pos))
    {
        val := StrReplace(nm1, ",") + 0
        nums.Push(val)

        if (nums.Length() >= 3)
            break

        pos += Max(1, StrLen(nm))
    }

    return SSOK_Expense_S2B_ResolveLeadingNumbers(nums, qty, unitPrice, amount)
}

; ------------------------------------------------------------
; 수량/단가/총액 확정
; q = 수량, p = 제시금액, t = 총제시금액
; ------------------------------------------------------------
SSOK_Expense_S2B_ResolveQPT(q, p, t, ByRef qty, ByRef unitPrice, ByRef amount)
{
    qty := ""
    unitPrice := ""
    amount := ""

    if (p = "" || p <= 0)
        return false

    unitPrice := p

    ; 수량이 화면에서 정상 복사된 경우
    if (q != "" && q > 0 && q = Round(q))
    {
        qty := Round(q)

        if (t != "" && t > 0)
            amount := t
        else
            amount := qty * unitPrice

        return true
    }

    ; 수량이 비어 있으면 총제시금액/제시금액으로만 복원합니다.
    if (t != "" && t > 0)
    {
        ratio := t / unitPrice
        inferred := Round(ratio)

        if (inferred >= 1 && Abs(ratio - inferred) < 0.000001)
        {
            qty := inferred
            amount := t
            return true
        }
    }

    return false
}

SSOK_Expense_S2B_NumberAt(cells, index)
{
    if !IsObject(cells) || index < 1 || index > cells.Length()
        return ""

    return SSOK_Expense_S2B_Number(cells[index])
}

SSOK_Expense_S2B_Number(s)
{
    s := SSOK_Expense_S2B_CleanCell(s)
    s := RegExReplace(s, "[\s" . Chr(160) . "　]", "")

    if RegExMatch(s, "^\d[\d,]*(?:\.\d+)?$")
        return StrReplace(s, ",") + 0

    return ""
}

SSOK_Expense_S2B_CleanCell(s)
{
    s := s . ""
    s := StrReplace(s, "`r", " ")
    s := StrReplace(s, "`n", " ")
    s := StrReplace(s, Chr(160), " ")
    s := StrReplace(s, "　", " ")
    s := RegExReplace(s, "i)<br\s*/?>", " ")
    s := RegExReplace(s, "[ `t]+", " ")
    return Trim(s, " |")
}

SSOK_Expense_S2B_IsProductText(s)
{
    if (s = "")
        return false

    compact := RegExReplace(s, "[\s" . Chr(160) . "　]", "")

    if (compact = "S2B" || compact = "Y" || compact = "N")
        return false

    if (compact = "구분" || compact = "요청자" || compact = "물품(용역)명/모델명"
        || compact = "유효기간" || compact = "수량" || compact = "제시금액"
        || compact = "총제시금액" || compact = "배송비묶음배송"
        || compact = "공급업체" || compact = "수의시담"
        || InStr(compact, "총계약금액"))
        return false

    if (InStr(compact, "javascript") || InStr(compact, "http")
        || InStr(compact, "[image]") || InStr(compact, "image")
        || InStr(compact, "fnSearch") || InStr(compact, "fnSupplyInfo")
        || InStr(compact, "fnBagain"))
        return false

    if RegExMatch(compact, "^\d{4}-\d{2}-\d{2}$")
        return false

    if RegExMatch(compact, "^\d[\d,]*(?:\.\d+)?$")
        return false

    if RegExMatch(compact, "^:?-{2,}:?$")
        return false

    return true
}

SSOK_Expense_S2B_HtmlText(html)
{
    if (html = "")
        return ""

    s := html
    s := RegExReplace(s, "is)<script\b[^>]*>.*?</script>", " ")
    s := RegExReplace(s, "is)<style\b[^>]*>.*?</style>", " ")
    s := RegExReplace(s, "is)<br\s*/?>", " ")
    s := RegExReplace(s, "is)</(?:td|th|tr|div|p|li)>", " ")
    s := RegExReplace(s, "is)<[^>]+>", " ")

    s := StrReplace(s, "&nbsp;", " ")
    s := StrReplace(s, "&#160;", " ")
    s := StrReplace(s, "&amp;", "&")
    s := StrReplace(s, "&lt;", "<")
    s := StrReplace(s, "&gt;", ">")
    s := StrReplace(s, "&quot;", """")
    s := StrReplace(s, "&#39;", "'")

    s := StrReplace(s, "`r", " ")
    s := StrReplace(s, "`n", " ")
    s := RegExReplace(s, "[ `t" . Chr(160) . "　]+", " ")

    return Trim(s)
}

; ============================================================================
; YES24 견적서 붙여넣기 전용 파서
;   번호 / 내용 / 규격 / 수량 / 예상단가 / 예상금액(참고용)
;
; 브라우저에서 표를 복사하면 실제 클립보드가 TSV(탭) 또는
; Markdown/파이프 표 형태로 들어올 수 있으므로 둘 다 처리합니다.
; 각 셀 뒤에 따라오는 "복사" 링크/문구는 입력 데이터에서 제거합니다.
; ============================================================================
SSOK_Expense_ParseYes24Paste(text)
{
    out := {rows: [], source: "YES24 견적서(붙여넣기)", total: 0, shipping: 0, quoteTotal: 0, grandTotal: 0, fractional: false, error: "", recognized: false}

    compactAll := RegExReplace(text, "[\s" . Chr(160) . "　|/·ㆍ_\-().]+", "")

    ; YES24 형식 A
    ; 번호 / 내용 / 규격 / 수량 / 예상단가 / 예상금액(참고용)
    isSimple := (InStr(compactAll, "번호") && InStr(compactAll, "내용")
        && InStr(compactAll, "규격") && InStr(compactAll, "수량")
        && InStr(compactAll, "예상단가") && InStr(compactAll, "예상금액"))

    ; YES24 도서 견적 형식 B
    ; NO. / 유형 / 서명 / 출판사 / ISBN / 수량 / 정가 / 정가총액 / 공급단가 / 공급총액
    isBook := (InStr(compactAll, "서명") && InStr(compactAll, "출판사")
        && InStr(compactAll, "ISBN") && InStr(compactAll, "수량")
        && InStr(compactAll, "공급단가") && InStr(compactAll, "공급총액"))

    if (!isSimple && !isBook)
        return out

    table := SSOK_Expense_ExcelBuildRows(text)
    if !IsObject(table) || !table.Length()
        return out

    headerRow := 0
    bookMap := ""

    ; ------------------------------------------------------------
    ; 형식 B: YES24 도서 견적서
    ; 서명=품목, 출판사=규격, 공급단가=단가, 공급총액=금액
    ; 유형/ISBN/정가/정가총액은 K-에듀파인 입력에서 제외
    ; ------------------------------------------------------------
    if (isBook)
    {
        for ri, row in table
        {
            if !IsObject(row)
                continue

            m := {no:0, title:0, publisher:0, qty:0, supplyPrice:0, supplyTotal:0}

            for ci, raw in row
            {
                cell := SSOK_Expense_Yes24CleanCell(raw)
                key := RegExReplace(cell, "[\s" . Chr(160) . "　.()]+", "")
                lower := key
                StringLower, lower, lower

                if (lower = "no" || key = "번호")
                    m.no := ci
                else if (key = "서명")
                    m.title := ci
                else if (key = "출판사")
                    m.publisher := ci
                else if (key = "수량")
                    m.qty := ci
                else if (key = "공급단가")
                    m.supplyPrice := ci
                else if (key = "공급총액")
                    m.supplyTotal := ci
            }

            if (m.title && m.publisher && m.qty && m.supplyPrice && m.supplyTotal)
            {
                headerRow := ri
                bookMap := m
                break
            }
        }

        if (!headerRow || !IsObject(bookMap))
            return out

        out.recognized := true
        out.source := "YES24 도서 견적서"

        expected := 1

        feeCol := 0, purposeCol := 0
    for col, header in table[headerRow] {
        label := RegExReplace(header, "[\s()]+")
        if (label = "조달수수료")
            feeCol := col
        if (label = "용도적요" || label = "용도" || label = "적요")
            purposeCol := col
    }
    Loop, % table.Length()
        {
            ri := A_Index
            if (ri <= headerRow)
                continue

            row := table[ri]
            if !IsObject(row)
                continue

            ; 번호 열이 있으면 1번부터 연속된 실제 도서 행만 인식
            if (bookMap.no)
            {
                noText := SSOK_Expense_Yes24CleanCell(SSOK_Expense_ExcelCell(row, bookMap.no))
                if !RegExMatch(noText, "^\d+$")
                    continue

                rowNo := noText + 0
                if (rowNo != expected)
                {
                    ; 합계/설명 행 또는 표 종료로 판단
                    if (rowNo < expected)
                        continue

                    out.error := "YES24 도서 견적서의 번호가 연속되지 않습니다. 문제 번호: " . rowNo
                    return out
                }
            }

            nameText := SSOK_Expense_Yes24CleanCell(SSOK_Expense_ExcelCell(row, bookMap.title))
            specText := SSOK_Expense_Yes24CleanCell(SSOK_Expense_ExcelCell(row, bookMap.publisher))
            qtyText := SSOK_Expense_Yes24CleanCell(SSOK_Expense_ExcelCell(row, bookMap.qty))
            priceText := SSOK_Expense_Yes24CleanCell(SSOK_Expense_ExcelCell(row, bookMap.supplyPrice))
            amountText := SSOK_Expense_Yes24CleanCell(SSOK_Expense_ExcelCell(row, bookMap.supplyTotal))

            qty := SSOK_Expense_Yes24Number(qtyText)
            unitPrice := SSOK_Expense_Yes24Number(priceText)
            amount := SSOK_Expense_Yes24Number(amountText)

            if (nameText = "" || qty = "" || qty <= 0)
                continue

            if (unitPrice = "" && amount = "")
                continue

            if (unitPrice = "")
                unitPrice := SSOK_Expense_CalcExpectedPrice(amount, qty, out)

            if (amount = "")
                amount := unitPrice * qty

            out.rows.Push({name:nameText, spec:specText, qty:qty, amount:amount, price:unitPrice})
            out.total += amount
            expected++
        }

        if (!out.rows.Length())
        {
            out.error := "YES24 도서 견적서 표는 확인했지만 도서 품목을 읽지 못했습니다.`nNO.부터 공급총액까지 표 전체를 선택하여 다시 복사해 주세요."
            return out
        }

        return out
    }

    ; ------------------------------------------------------------
    ; 형식 A: 기존 YES24 웹 견적서 붙여넣기
    ; ------------------------------------------------------------
    for ri, row in table
    {
        if !IsObject(row)
            continue

        joined := ""
        for _, cell in row
            joined .= SSOK_Expense_Yes24CleanCell(cell)

        h := RegExReplace(joined, "[\s" . Chr(160) . "　|/·ㆍ_\-().]+", "")
        if (InStr(h, "번호") && InStr(h, "내용") && InStr(h, "규격")
            && InStr(h, "수량") && InStr(h, "예상단가") && InStr(h, "예상금액"))
        {
            headerRow := ri
            break
        }
    }

    if (!headerRow)
        return out

    out.recognized := true

    ; 기본 YES24 데이터 열:
    ; 1 번호 / 2 내용 / 3 규격 / 4 수량 / 5 예상단가 / 6 예상금액(참고용)
    Loop, % table.Length()
    {
        ri := A_Index
        if (ri <= headerRow)
            continue

        row := table[ri]
        if !IsObject(row) || row.Length() < 5
            continue

        noText := SSOK_Expense_Yes24CleanCell(row[1])
        if !RegExMatch(noText, "^\d+$")
            continue

        ; 6열 정상형을 우선 사용합니다.
        if (row.Length() >= 6)
        {
            nameText := SSOK_Expense_Yes24CleanCell(row[2])
            specText := SSOK_Expense_Yes24CleanCell(row[3])
            qtyText := SSOK_Expense_Yes24CleanCell(row[4])
            priceText := SSOK_Expense_Yes24CleanCell(row[5])
            amountText := SSOK_Expense_Yes24CleanCell(row[6])
        }
        else
        {
            ; 규격 빈 셀이 복사 과정에서 사라져 5열이 된 경우도 허용합니다.
            nameText := SSOK_Expense_Yes24CleanCell(row[2])
            specText := ""
            qtyText := SSOK_Expense_Yes24CleanCell(row[3])
            priceText := SSOK_Expense_Yes24CleanCell(row[4])
            amountText := SSOK_Expense_Yes24CleanCell(row[5])
        }

        qty := SSOK_Expense_Yes24Number(qtyText)
        unitPrice := SSOK_Expense_Yes24Number(priceText)
        amount := SSOK_Expense_Yes24Number(amountText)

        if (nameText = "" || qty = "" || qty <= 0)
            continue

        if (unitPrice = "" && amount = "")
            continue

        if (unitPrice = "")
            unitPrice := SSOK_Expense_CalcExpectedPrice(amount, qty, out)

        if (amount = "")
            amount := unitPrice * qty

        out.rows.Push({name:nameText, spec:specText, qty:qty, amount:amount, price:unitPrice})
        out.total += amount
    }

    if (!out.rows.Length())
    {
        out.error := "YES24 견적서 표는 확인했지만 품목을 읽지 못했습니다.`n번호부터 예상금액(참고용)까지 표 전체를 선택하여 다시 복사해 주세요."
        return out
    }

    return out
}

SSOK_Expense_Yes24CleanCell(s)
{
    s := SSOK_Expense_ExcelCleanCell(s)

    ; ChatGPT/Markdown 형태로 전달된 복사 링크
    ; 예: [*복사*](javascript:void(0))
    s := RegExReplace(s, "i)\[\*{0,2}복사\*{0,2}\]\([^`r`n]*\)\s*$", "")

    ; 브라우저의 일반 텍스트 복사 버튼이 셀 끝에 남은 경우
    s := RegExReplace(s, "\s+\*{0,2}복사\*{0,2}\s*$", "")

    ; Markdown 이스케이프가 남은 경우 정리
    s := StrReplace(s, "\(", "(")
    s := StrReplace(s, "\)", ")")
    s := StrReplace(s, "\:", ":")

    return Trim(s)
}

SSOK_Expense_Yes24Number(s)
{
    s := SSOK_Expense_Yes24CleanCell(s)

    if RegExMatch(s, "-?\d[\d,]*(?:\.\d+)?", m)
        return StrReplace(m, ",") + 0

    return ""
}

; ============================================================================
; Excel / 스프레드시트 표 전용 파서
; ============================================================================
SSOK_Expense_ParseExcelTable(text)
{
    out := {rows: [], source: "엑셀 견적서(헤더 자동인식)", total: 0, shipping: 0, quoteTotal: 0, grandTotal: 0, fractional: false, error: "", recognized: false, skipped: 0}

    table := SSOK_Expense_ExcelBuildRows(text)
    if !IsObject(table) || !table.Length()
        return out

    headerRow := 0
    map := ""
    bestScore := -1
    maxScan := Min(table.Length(), 30)

    Loop, %maxScan%
    {
        ri := A_Index
        row := table[ri]
        candidate := SSOK_Expense_ExcelBuildHeaderMap(row)

        if !IsObject(candidate)
            continue

        if (candidate.score > bestScore)
        {
            bestScore := candidate.score
            headerRow := ri
            map := candidate
        }
    }

    if (!headerRow || !IsObject(map) || !SSOK_Expense_ExcelHeaderValid(map))
        return out

    out.recognized := true

    Loop, % table.Length()
    {
        ri := A_Index
        if (ri <= headerRow)
            continue

        row := table[ri]

        if !IsObject(row)
            continue

        if (SSOK_Expense_ExcelRowBlank(row))
            continue

        itemText := SSOK_Expense_ExcelCell(row, map.item)
        nameText := SSOK_Expense_ExcelCell(row, map.name)
        combinedText := SSOK_Expense_ExcelCell(row, map.nameSpec)
        specText := SSOK_Expense_ExcelCell(row, map.spec)
        authorText := SSOK_Expense_ExcelCell(row, map.author)
        publisherText := SSOK_Expense_ExcelCell(row, map.publisher)

        qtyRaw := SSOK_Expense_ExcelCell(row, map.qty)
        priceRaw := SSOK_Expense_ExcelCell(row, map.unitprice)
        amountRaw := SSOK_Expense_ExcelCell(row, map.amount)

        qty := SSOK_Expense_ExcelNumber(qtyRaw)
        unitPrice := SSOK_Expense_ExcelNumber(priceRaw)
        amount := SSOK_Expense_ExcelNumber(amountRaw)

        ; 수량·단가·금액이 전부 빈 행은 제목/구분행으로 제외
        if (qty = "" && unitPrice = "" && amount = "")
        {
            out.skipped++
            continue
        }

        ; 수량이 없으면 합계/설명행 가능성이 높으므로 제외
        if (qty = "" || qty <= 0)
        {
            out.skipped++
            continue
        }

        ; 단가와 금액이 모두 없으면 가격을 만들 수 없으므로 제외
        if (unitPrice = "" && amount = "")
        {
            out.skipped++
            continue
        }

        content := ""
        spec := ""

        ; 품목/규격 하나의 열
        if (combinedText != "")
        {
            content := combinedText
        }
        ; 품목+품명이 둘 다 있는 표
        else if (itemText != "")
        {
            content := itemText

            if (nameText != "")
                spec := nameText

            if (specText != "")
            {
                if (spec != "")
                    spec .= " / " . specText
                else
                    spec := specText
            }
        }
        else
        {
            content := nameText
            spec := specText
        }

        ; 도서 견적서의 저자/출판사는 K-에듀파인 규격으로 함께 입력합니다.
        authorText := SSOK_Expense_ExcelCleanCell(authorText)
        publisherText := SSOK_Expense_ExcelCleanCell(publisherText)

        if (authorText != "")
        {
            if (spec != "")
                spec .= " / " . authorText
            else
                spec := authorText
        }

        if (publisherText != "")
        {
            if (spec != "")
                spec .= " / " . publisherText
            else
                spec := publisherText
        }

        content := SSOK_Expense_ExcelCleanCell(content)
        spec := SSOK_Expense_ExcelCleanCell(spec)

        if (content = "")
        {
            out.skipped++
            continue
        }

        ; Excel은 명시된 단가를 우선 사용
        if (unitPrice != "")
        {
            price := unitPrice

            if (amount = "")
                amount := unitPrice * qty
        }
        else
        {
            price := SSOK_Expense_CalcExpectedPrice(amount, qty, out)
        if (price = Round(price))
            price := Round(price)
        }

        if (amount = "")
            amount := price * qty

        out.rows.Push({name:content, spec:spec, qty:qty, amount:amount, price:unitPrice, unit:SSOK_Expense_ExcelCell(row, map.unit), procurementFee:StrReplace(SSOK_Expense_ExcelCell(row, feeCol), ","), purpose:SSOK_Expense_ExcelCell(row, purposeCol)})
        out.total += amount
    }

    if (!out.rows.Length())
    {
        out.error := "엑셀 표의 머리글은 찾았지만 입력할 품목 행을 찾지 못했습니다.`n수량과 단가 또는 금액이 있는 행이 포함되도록 다시 복사해 주세요."
        return out
    }

    return out
}

SSOK_Expense_ExcelBuildRows(text)
{
    if InStr(text, "`t")
        return SSOK_Expense_ParseTSV(text)

    rows := []
    text := StrReplace(text, "`r")

    for _, raw in StrSplit(text, "`n")
    {
        line := Trim(raw)

        if (line = "")
            continue

        if (SubStr(line, 1, 1) != "|")
            continue

        line := Trim(line, "|")

        if RegExMatch(line, "^[\s|:\-]+$")
            continue

        row := []
        for _, cell in StrSplit(line, "|")
            row.Push(SSOK_Expense_ExcelCleanCell(cell))

        rows.Push(row)
    }

    return rows
}

SSOK_Expense_ParseTSV(text)
{
    rows := []
    row := []
    cell := ""
    inQuote := false
    i := 1
    len := StrLen(text)

    while (i <= len)
    {
        ch := SubStr(text, i, 1)

        if (ch = """")
        {
            next := (i < len ? SubStr(text, i + 1, 1) : "")

            if (inQuote && next = """")
            {
                cell .= """"
                i += 2
                continue
            }

            inQuote := !inQuote
            i++
            continue
        }

        if (!inQuote && ch = "`t")
        {
            row.Push(SSOK_Expense_ExcelCleanCell(cell))
            cell := ""
            i++
            continue
        }

        if (!inQuote && (ch = "`r" || ch = "`n"))
        {
            if (ch = "`r" && i < len && SubStr(text, i + 1, 1) = "`n")
                i++

            row.Push(SSOK_Expense_ExcelCleanCell(cell))
            cell := ""

            if (!SSOK_Expense_ExcelRowBlank(row))
                rows.Push(row)

            row := []
            i++
            continue
        }

        cell .= ch
        i++
    }

    if (cell != "" || row.Length())
    {
        row.Push(SSOK_Expense_ExcelCleanCell(cell))

        if (!SSOK_Expense_ExcelRowBlank(row))
            rows.Push(row)
    }

    return rows
}

SSOK_Expense_ExcelBuildHeaderMap(row)
{
    m := {no:0, item:0, name:0, nameSpec:0, spec:0, author:0, publisher:0, qty:0, unit:0, unitprice:0, amount:0, remark:0, g2b:0, score:0}

    if !IsObject(row)
        return m

    for i, raw in row
    {
        kind := SSOK_Expense_ExcelHeaderKind(raw)

        if (kind = "")
            continue

        if (kind = "no" && !m.no)
            m.no := i
        else if (kind = "item" && !m.item)
            m.item := i
        else if (kind = "name" && !m.name)
            m.name := i
        else if (kind = "name_spec" && !m.nameSpec)
            m.nameSpec := i
        else if (kind = "spec" && !m.spec)
            m.spec := i
        else if (kind = "author" && !m.author)
            m.author := i
        else if (kind = "publisher" && !m.publisher)
            m.publisher := i
        else if (kind = "qty" && !m.qty)
            m.qty := i
        else if (kind = "unit" && !m.unit)
            m.unit := i
        else if (kind = "unitprice" && !m.unitprice)
            m.unitprice := i
        else if (kind = "amount" && !m.amount)
            m.amount := i
        else if (kind = "remark" && !m.remark)
            m.remark := i
        else if (kind = "g2b" && !m.g2b)
            m.g2b := i
    }

    if (m.item || m.name || m.nameSpec)
        m.score += 6

    if (m.spec)
        m.score += 2

    if (m.qty)
        m.score += 5

    if (m.unitprice)
        m.score += 5

    if (m.amount)
        m.score += 5

    if (m.no)
        m.score += 1

    if (m.unit)
        m.score += 1

    return m
}

SSOK_Expense_ExcelHeaderValid(m)
{
    if !IsObject(m)
        return false

    hasContent := (m.item || m.name || m.nameSpec)
    hasPriceInfo := (m.unitprice || m.amount)

    return (hasContent && m.qty && hasPriceInfo)
}

SSOK_Expense_ExcelHeaderKind(s)
{
    s := SSOK_Expense_ExcelCleanCell(s)

    compact := RegExReplace(s, "[\s" . Chr(160) . "　/·ㆍ_\-().]+", "")
    lower := compact
    StringLower, lower, lower

    if (lower = "no" || compact = "번호" || compact = "순번")
        return "no"

    if (InStr(compact, "품목규격") || InStr(compact, "품명규격"))
        return "name_spec"

    if (compact = "품목" || compact = "상품" || compact = "물품")
        return "item"

    if (compact = "품명" || compact = "상품명" || compact = "내용" || compact = "도서명")
        return "name"

    if (compact = "저자")
        return "author"

    if (compact = "출판사")
        return "publisher"

    if (compact = "규격" || compact = "사이즈"
        || lower = "spec" || lower = "specification" || lower = "size")
        return "spec"

    if (compact = "수량" || lower = "quantity" || lower = "qty")
        return "qty"

    if (compact = "단위" || lower = "unit")
        return "unit"

    if (compact = "단가" || compact = "예상단가"
        || compact = "판매가" || compact = "판매단가" || compact = "가격"
        || lower = "unitprice" || lower = "price" || lower = "sellingprice")
        return "unitprice"

    if (compact = "금액" || compact = "합계" || compact = "총액"
        || compact = "공급합계" || compact = "공급가" || compact = "공급가액"
        || compact = "공급금액" || lower = "amount" || lower = "total")
        return "amount"

    if (compact = "비고" || compact = "참고" || lower = "remark" || lower = "remarks")
        return "remark"

    if (InStr(compact, "G2B") || InStr(compact, "식별번호") || InStr(compact, "조달식별번호"))
        return "g2b"

    return ""
}

SSOK_Expense_ExcelCell(row, idx)
{
    if (!idx || !IsObject(row) || idx > row.Length())
        return ""

    return SSOK_Expense_ExcelCleanCell(row[idx])
}

SSOK_Expense_ExcelCleanCell(s)
{
    s := s . ""

    s := RegExReplace(s, "i)<br\s*/?>", " ")
    s := StrReplace(s, "`r", " ")
    s := StrReplace(s, "`n", " ")
    s := StrReplace(s, "\:", ":")
    s := StrReplace(s, "\*", "*")
    s := StrReplace(s, Chr(160), " ")
    s := StrReplace(s, "　", " ")
    s := RegExReplace(s, "[ `t]+", " ")

    return Trim(s)
}

SSOK_Expense_ExcelNumber(s)
{
    s := SSOK_Expense_ExcelCleanCell(s)

    if (s = "")
        return ""

    s := StrReplace(s, "*")
    s := StrReplace(s, ",")
    s := StrReplace(s, "원")
    s := StrReplace(s, Chr(8361))
    s := StrReplace(s, Chr(65510))
    s := StrReplace(s, " ")

    negative := false
    if RegExMatch(s, "^\((.+)\)$", m)
    {
        s := m1
        negative := true
    }

    if !RegExMatch(s, "^-?\d+(?:\.\d+)?$")
        return ""

    n := s + 0

    if (negative)
        n := -Abs(n)

    return n
}

SSOK_Expense_ExcelRowBlank(row)
{
    if !IsObject(row)
        return true

    for _, cell in row
    {
        if (SSOK_Expense_ExcelCleanCell(cell) != "")
            return false
    }

    return true
}

SSOK_Expense_NewGenericResult()
{
    return {rows: [], source: "일반 견적서(헤더 자동인식)", total: 0, shipping: 0, quoteTotal: 0, grandTotal: 0, fractional: false, error: ""}
}

; ------------------------------------------------------------
; 탭/마크다운 표 형태
; ------------------------------------------------------------
SSOK_Expense_ParseGenericTabbed(text)
{
    out := SSOK_Expense_NewGenericResult()
    text := StrReplace(text, "`r")
    lines := StrSplit(text, "`n")

    headerKinds := ""
    headerCount := 0
    headerLineIndex := 0

    for li, rawLine in lines
    {
        line := Trim(rawLine, " `t" . Chr(160))
        if (line = "")
            continue

        ; Markdown 표 복사도 탭형식으로 변환
        if (SubStr(line, 1, 1) = "|")
        {
            line := Trim(line, "|")
            line := Trim(RegExReplace(line, " *\| *", "`t"), " `t")
        }

        if !InStr(line, "`t")
            continue

        cells := StrSplit(line, "`t")
        kinds := []
        hasNo := false
        hasName := false
        hasQty := false
        hasTotal := false
        hasAmount := false
        hasVat := false

        for ci, cell in cells
        {
            kind := SSOK_Expense_HeaderKind(cell)
            kinds.Push(kind)

            if (kind = "no")
                hasNo := true
            else if (kind = "name" || kind = "name_spec")
                hasName := true
            else if (kind = "qty")
                hasQty := true
            else if (kind = "total")
                hasTotal := true
            else if (kind = "amount")
                hasAmount := true
            else if (kind = "vat")
                hasVat := true
        }

        ; 합계가 있으면 최우선. 합계가 없을 때는 VAT도 없는 단순 금액표만 허용.
        finalOK := hasTotal || (hasAmount && !hasVat)

        if (hasNo && hasName && hasQty && finalOK)
        {
            headerKinds := kinds
            headerCount := cells.Length()
            headerLineIndex := li
            break
        }
    }

    if !IsObject(headerKinds)
        return ""

    expected := 1
    started := false

    Loop, % lines.Length()
    {
        li := A_Index
        if (li <= headerLineIndex)
            continue

        line := Trim(lines[li], " `t" . Chr(160))
        if (line = "")
            continue

        if (SubStr(line, 1, 1) = "|")
        {
            line := Trim(line, "|")
            line := Trim(RegExReplace(line, " *\| *", "`t"), " `t")
        }

        if !InStr(line, "`t")
            continue

        cells := StrSplit(line, "`t")
        while (cells.Length() && Trim(cells[cells.Length()]) = "")
            cells.Pop()

        ; 표 구분선은 건너뜀
        if (cells.Length() && RegExMatch(Trim(cells[1]), "^-+$"))
            continue

        noIdx := SSOK_Expense_FindHeaderIndex(headerKinds, "no")
        if (noIdx <= 0 || noIdx > cells.Length())
            continue

        rowNoText := Trim(cells[noIdx])
        if !RegExMatch(rowNoText, "^\d+$")
            continue

        rowNo := rowNoText + 0
        if (!started && rowNo != 1)
            continue

        if (rowNo != expected)
        {
            out.error := "일반 견적서의 품목 번호가 1번부터 연속되지 않습니다. 문제 번호: " . rowNo
            return out
        }

        started := true
        row := SSOK_Expense_GenericRowFromCells(cells, headerKinds, out)
        if !IsObject(row)
            return out

        out.rows.Push(row)
        out.total += row.amount
        expected++
    }

    if (!out.rows.Length())
        return ""

    return out
}

SSOK_Expense_FindHeaderIndex(kinds, wanted)
{
    for i, kind in kinds
    {
        if (kind = wanted)
            return i
    }
    return 0
}

SSOK_Expense_GenericRowFromCells(cells, kinds, ByRef out)
{
    name := ""
    spec := ""
    qty := ""
    finalAmount := ""
    amountValue := ""
    hasVatValue := false

    for i, kind in kinds
    {
        if (i > cells.Length())
            continue

        value := Trim(cells[i], " " . Chr(160))

        if (kind = "name" || kind = "name_spec")
        {
            if (name = "")
                name := value
        }
        else if (kind = "spec")
        {
            spec := value
        }
        else if (kind = "qty")
        {
            qty := SSOK_Expense_Number(value)
        }
        else if (kind = "total")
        {
            finalAmount := SSOK_Expense_Number(value)
        }
        else if (kind = "amount")
        {
            amountValue := SSOK_Expense_Number(value)
        }
        else if (kind = "vat")
        {
            if (SSOK_Expense_Number(value) != "")
                hasVatValue := true
        }
    }

    if (finalAmount = "" && !hasVatValue)
        finalAmount := amountValue

    if (name = "" || qty = "" || qty <= 0 || finalAmount = "" || finalAmount < 0)
    {
        out.error := "일반 견적서에서 품명·수량·합계를 정확히 읽지 못했습니다."
        return ""
    }

    price := SSOK_Expense_CalcExpectedPrice(finalAmount, qty, out)
    return {name:name, spec:spec, qty:qty, amount:finalAmount, price:price}
}

; ------------------------------------------------------------
; 셀 하나가 한 줄씩 복사되는 표 형태
; ------------------------------------------------------------
SSOK_Expense_ParseGenericVertical(text)
{
    out := SSOK_Expense_NewGenericResult()
    text := StrReplace(text, "`r")
    rawLines := StrSplit(text, "`n")
    lines := []

    for _, raw in rawLines
    {
        line := Trim(raw, " `t" . Chr(160))
        if (line = "")
            continue

        ; markdown 장식 제거
        line := Trim(line, "|")
        if (line = "" || RegExMatch(line, "^[-: |]+$"))
            continue

        lines.Push(line)
    }

    if (lines.Length() < 5)
        return ""

    ; 첫 번째 데이터 번호 1을 찾고, 그 앞에서 가장 가까운 No/번호 헤더를 찾습니다.
    firstData := 0
    Loop, % lines.Length()
    {
        if (Trim(lines[A_Index]) = "1")
        {
            firstData := A_Index
            break
        }
    }

    if (!firstData)
        return ""

    headerStart := 0
    i := firstData - 1
    while (i >= 1)
    {
        if (SSOK_Expense_HeaderKind(lines[i]) = "no")
        {
            headerStart := i
            break
        }
        i--
    }

    if (!headerStart)
        return ""

    schema := []
    previousKind := ""

    Loop, % (firstData - headerStart)
    {
        idx := headerStart + A_Index - 1
        kind := SSOK_Expense_HeaderKind(lines[idx])

        ; 알 수 없는 머리글도 실제 열일 수 있으므로 ignore 열로 보존
        if (kind = "")
            kind := "ignore"

        ; 품명/Description, 수량/Quantity처럼 같은 열의 한글/영문이 연속되면 하나로 합침
        if (kind = previousKind)
            continue

        schema.Push(kind)
        previousKind := kind
    }

    if (!SSOK_Expense_GenericSchemaValid(schema))
        return ""

    pos := firstData
    expected := 1

    while (pos <= lines.Length())
    {
        if (Trim(lines[pos]) != expected . "")
            break

        pos++
        vals := {}
        parseOK := true

        Loop, % schema.Length()
        {
            si := A_Index
            kind := schema[si]

            if (kind = "no")
                continue

            if (pos > lines.Length())
            {
                parseOK := false
                break
            }

            current := Trim(lines[pos], " " . Chr(160))
            nextKind := (si < schema.Length() ? schema[si + 1] : "")

            ; 규격은 선택사항. 다음 열 형식이 이미 맞으면 규격은 빈칸으로 간주.
            if (kind = "spec")
            {
                if (nextKind != "" && SSOK_Expense_ValueLooksLikeKind(current, nextKind))
                {
                    vals.spec := ""
                    continue
                }

                vals.spec := current
                pos++
                continue
            }

            ; 단위도 원본에서 비어 있을 수 있으며 K-에듀파인에는 어차피 "개"를 사용.
            if (kind = "unit")
            {
                if (nextKind = "qty" && SSOK_Expense_ValueLooksLikeKind(current, "qty"))
                    continue

                pos++
                continue
            }

            if (kind = "ignore")
            {
                pos++
                continue
            }

            if (kind = "name" || kind = "name_spec")
            {
                vals.name := current
                pos++
                continue
            }

            if (kind = "qty")
            {
                n := SSOK_Expense_Number(current)
                if (n = "" || n <= 0)
                {
                    parseOK := false
                    break
                }
                vals.qty := n
                pos++
                continue
            }

            if (kind = "total" || kind = "amount" || kind = "vat" || kind = "supply" || kind = "unitprice")
            {
                n := SSOK_Expense_Number(current)
                if (n = "")
                {
                    parseOK := false
                    break
                }
                vals[kind] := n
                pos++
                continue
            }
        }

        if (!parseOK)
        {
            out.error := "일반 견적서의 " . expected . "번 품목을 읽는 중 열 구분에 실패했습니다."
            return out
        }

        name := vals.HasKey("name") ? vals.name : ""
        spec := vals.HasKey("spec") ? vals.spec : ""
        qty := vals.HasKey("qty") ? vals.qty : ""

        if (vals.HasKey("total"))
            finalAmount := vals.total
        else if (vals.HasKey("amount") && !vals.HasKey("vat"))
            finalAmount := vals.amount
        else
            finalAmount := ""

        if (name = "" || qty = "" || finalAmount = "")
        {
            out.error := "일반 견적서의 " . expected . "번 품목에서 품명·수량·합계를 찾지 못했습니다."
            return out
        }

        price := SSOK_Expense_CalcExpectedPrice(finalAmount, qty, out)
        out.rows.Push({name:name, spec:spec, qty:qty, amount:finalAmount, price:price})
        out.total += finalAmount
        expected++
    }

    if (!out.rows.Length())
        return ""

    return out
}

SSOK_Expense_GenericSchemaValid(schema)
{
    hasNo := false
    hasName := false
    hasQty := false
    hasTotal := false
    hasAmount := false
    hasVat := false

    for _, kind in schema
    {
        if (kind = "no")
            hasNo := true
        else if (kind = "name" || kind = "name_spec")
            hasName := true
        else if (kind = "qty")
            hasQty := true
        else if (kind = "total")
            hasTotal := true
        else if (kind = "amount")
            hasAmount := true
        else if (kind = "vat")
            hasVat := true
    }

    return (hasNo && hasName && hasQty && (hasTotal || (hasAmount && !hasVat)))
}

SSOK_Expense_ValueLooksLikeKind(value, kind)
{
    if (kind = "qty" || kind = "total" || kind = "amount" || kind = "vat" || kind = "supply" || kind = "unitprice")
        return (SSOK_Expense_Number(value) != "")

    if (kind = "unit")
        return RegExMatch(Trim(value), "i)^(EA|PCS?|SET|개|식|대|권|매|병|박스|BOX)$")

    return false
}

SSOK_Expense_HeaderKind(s)
{
    s := Trim(s, " `t" . Chr(160))
    s := StrReplace(s, "*")
    compact := RegExReplace(s, "[\s/·ㆍ_\-().]+", "")

    if RegExMatch(s, "i)^(No\.?|번호|순번)$")
        return "no"

    ; 품목/규격이 한 셀에 같이 있는 경우 내용으로 사용하고 규격은 비워 둡니다.
    if (InStr(compact, "품목규격") || InStr(compact, "품명규격"))
        return "name_spec"

    if RegExMatch(s, "i)(품명|품목|상품명|내용|Description\s*of\s*goods)")
        return "name"

    if RegExMatch(s, "i)^(규격|Spec|Specification)$")
        return "spec"

    if RegExMatch(s, "i)^(수량|Quantity|Qty\.?)$")
        return "qty"

    if RegExMatch(s, "i)^(단위|Unit)$")
        return "unit"

    if RegExMatch(s, "i)^(단가|Unit\s*Price)$")
        return "unitprice"

    if RegExMatch(s, "i)^(공급가|공급가액|공급금액|Supply\s*Amount)$")
        return "supply"

    if RegExMatch(s, "i)^(부가세|세액|VAT)$")
        return "vat"

    if RegExMatch(s, "i)^(합계|Total|총액|공급합계)$")
        return "total"

    if RegExMatch(s, "i)^(금액|Amount)$")
        return "amount"

    return ""
}

; 최종 합계 ÷ 수량으로 K-에듀파인 예상단가 생성
SSOK_Expense_CalcExpectedPrice(amount, qty, ByRef out)
{
    if (Mod(amount, qty) = 0)
        return amount / qty

    scaledPrice := Ceil((amount * 1000) / qty)
    price := RTrim(RTrim(Format("{:.3f}", scaledPrice / 1000), "0"), ".")
    out.fractional := true
    return price
}

SSOK_Expense_Number(s)
{
    s := StrReplace(s, "*")
    s := Trim(StrReplace(StrReplace(s, ","), "원"))
    return RegExMatch(s, "^\d+(?:\.\d+)?$") ? s + 0 : ""
}

SSOK_Expense_Write()
{
    global SSOK_ExpenseMode

    showProgress := (SSOK_ExpenseMode = "all")

    if (showProgress)
        SSOK_Expense_ShowRegisterProgress()

    try
    {
        return SSOK_Expense_Write_Impl()
    }
    finally
    {
        if (showProgress)
            SSOK_Expense_HideRegisterProgress()
    }
}

SSOK_Expense_ShowRegisterProgress()
{
    global SSOK_ExpenseRegisterProgressVisible

    Gui, SSOKExpenseRegisterProgress:Destroy
    Gui, SSOKExpenseRegisterProgress:New, +AlwaysOnTop -Caption +ToolWindow +Border +E0x20
    Gui, SSOKExpenseRegisterProgress:Color, FFE066
    Gui, SSOKExpenseRegisterProgress:Margin, 34, 24
    Gui, SSOKExpenseRegisterProgress:Font, s26 Bold c202020, Malgun Gothic

    ; 실제 Text 컨트롤 2개로 분리하여 확실히 두 줄 표시
    Gui, SSOKExpenseRegisterProgress:Add, Text, w500 h52 Center c202020, 등록 작업중
    Gui, SSOKExpenseRegisterProgress:Add, Text, y+4 w500 h44 Center c202020, 마우스를 움직이지 마세요

    Gui, SSOKExpenseRegisterProgress:Show, AutoSize Center NoActivate
    SSOK_ExpenseRegisterProgressVisible := true
}

SSOK_Expense_HideRegisterProgress()
{
    global SSOK_ExpenseRegisterProgressVisible
    Gui, SSOKExpenseRegisterProgress:Destroy
    SSOK_ExpenseRegisterProgressVisible := false
}

SSOK_Expense_ShowBudgetNotice()
{
    Gui, SSOKExpenseBudgetNotice:Destroy
    Gui, SSOKExpenseBudgetNotice:New, +AlwaysOnTop -Caption +ToolWindow +Border +E0x20
    Gui, SSOKExpenseBudgetNotice:Color, FFE066
    Gui, SSOKExpenseBudgetNotice:Margin, 28, 24
    Gui, SSOKExpenseBudgetNotice:Font, s20 Bold c202020, Malgun Gothic
    Gui, SSOKExpenseBudgetNotice:Add, Text, w760 h74 Center +0x200, K-에듀파인 품의등록 메뉴에서 예산선택을 먼저 진행해주세요
    Gui, SSOKExpenseBudgetNotice:Show, AutoSize Center NoActivate
    SetTimer, SSOKExpenseBudgetNoticeClose, -3000
}

SSOK_Expense_Write_Impl()
{
    global SSOK_ExpenseBusy, SSOK_ExpenseCancel, SSOK_ExpenseReady, SSOK_ExpenseRows
    global SSOK_ExpenseStage, SSOK_ExpenseMode, SSOK_ExpensePendingAdd
    global SSOK_ExpenseAddButtonCache
    global SSOK_ExpenseEdufineRootHwnd

    target := WinExist("A")
    if (!target)
        return

    needRows := SSOK_ExpenseRows.Length()
    if (needRows <= 0)
        return
    if ((WinActive("ahk_exe msedge.exe") || WinActive("ahk_exe chrome.exe")) && SSOK_ExpenseStage != "resume-input")
        return SSOK_Expense_WriteBrowser(target)

    if (IsObject(SSOK_ExpensePendingAdd) && SSOK_ExpensePendingAdd.target != target)
    {
        SSOK_Expense_HideRegisterProgress()
        SSOK_Expense_ShowBudgetNotice()
        return
    }
    SSOK_ExpenseBusy := true
    SSOK_ExpenseCancel := false
    if (SSOK_ExpenseStage = "resume-input")
    {
        SSOK_ExpensePendingAdd := ""
        SSOK_Expense_DoInput(target, SSOK_ExpenseMode != "items")
        return
    }
    if (SSOK_ExpenseMode = "items" || SSOK_ExpenseMode = "cause")
    {
        SSOK_Expense_Log((SSOK_ExpenseMode = "cause" ? "cause-action-start rows=" : "items-only-start rows=") . needRows)
        ToolTip
        SSOK_Expense_DoInput(target, false)
        return
    }
    SSOK_ExpenseAddButtonCache := ""
    SSOK_ExpenseEdufineRootHwnd := 0
    global SSOK_ExpenseResolvedRowPath, SSOK_ExpenseLastError
    ; 경로 문자열은 다음 실행에도 유지하되, COM 객체와 창 핸들은 위에서 초기화합니다.
    SSOK_ExpenseLastError := ""
    SSOK_Expense_Log("write-start rows=" . needRows)

    WinActivate, ahk_id %target%
    WinWaitActive, ahk_id %target%,, 2
    if (ErrorLevel)
    {
        SSOK_ExpenseBusy := false
        return
    }

    ; --------------------------------------------------------
    ; 이 단계에서는 오직 행추가 버튼만 확보합니다.
    ; 개요/제목 객체는 품목 입력이 모두 끝난 뒤에만 접근합니다.
    ; --------------------------------------------------------
    if (!SSOK_Expense_MSAA_PrepareAddButtonOnly(target))
    {
        SSOK_ExpenseBusy := false
        SSOK_ExpenseReady := true
        SSOK_ExpenseStage := "auto"
        ToolTip
        MsgBox, 48, 간편 지출품의, 행추가 버튼을 찾지 못했습니다.`n%SSOK_ExpenseLastError%`n품목 표와 행추가 버튼이 보이는 상태에서 다시 Win+1을 눌러 주세요.`n진단 기록: ssok_expense_diagnostic.log
        return
    }

    ; --------------------------------------------------------
    ; 행추가와 품목 입력을 마친 다음 개요, 제목 순으로 입력합니다.
    if (!SSOK_ExpenseRegisterProgressVisible)
        ToolTip, % needRows . "개 행 생성 중..."

    currentRows := SSOK_Expense_ItemRowSnapshot(target)
    remaining := needRows
    if (IsObject(SSOK_ExpensePendingAdd))
    {
        remaining := SSOK_Expense_RemainingRows(SSOK_ExpensePendingAdd.before, currentRows, needRows)
        if (remaining <= 0)
        {
            ; 이미 모든 행이 있거나 행 수를 확정할 수 없으면 추가 클릭을 하지 않습니다.
            SSOK_ExpenseBusy := false
            SSOK_ExpenseReady := true
            SSOK_ExpenseStage := "resume-input"
            ToolTip
            MsgBox, 64, 간편 지출품의, 견적서는 그대로 보관 중입니다.`n입력할 빈 행을 필요한 수만큼 준비하고 첫 행의 '품명' 칸을 클릭한 뒤 Win+1을 누르세요.`n다음에는 행추가 없이 저장된 견적서를 입력합니다.
            return
        }
        SSOK_Expense_Log("resume-add remaining=" . remaining . " currentRows=" . currentRows)
    }
    else
        SSOK_ExpensePendingAdd := {target:target, before:currentRows}
    if (!SSOK_Expense_AddRowsOneClick(target, remaining)
        || !SSOK_Expense_MSAA_IsFixedAddButton(SSOK_ExpenseAddButtonCache))
    {
        SSOK_Expense_Log("row-add-stopped: " . SSOK_ExpenseLastError)
        SSOK_Expense_StopForBudget()
        ToolTip
        SSOK_Expense_HideRegisterProgress()
        SSOK_Expense_ShowBudgetNotice()
        return
    }
    SSOK_ExpensePendingAdd := ""
    ; 마지막 행 생성 및 포커스 반영 시간
    Sleep, 70

    ; N개 생성 후 마지막 생성 행에 있으므로 첫 행까지 N-1칸 위로 이동.
    ; 대량 행에서는 {Up 31} 같은 묶음 전송을 Nexacro가 놓칠 수 있으므로
    ; 한 칸씩 보내어 정확하게 첫 행으로 이동합니다.
    upCount := needRows - 1
    if (upCount > 0)
    {
        Loop, %upCount%
        {
            if (!SSOK_Expense_Active(target))
            {
                SSOK_ExpenseBusy := false
                SSOK_ExpenseReady := false
                return
            }
            SendInput, {Up}
            Sleep, 28
        }
    }

    ; 스크롤/포커스 반영 대기
    Sleep, 220

    ToolTip
    ; Busy는 DoInput의 finally에서만 해제합니다.
    SSOK_ExpenseStage := "input"

    ; 다시 Win+1을 누르지 않고 바로 기존 입력
    SSOK_Expense_DoInput(target)
}

SSOK_Expense_DoInput(target, includeDetails := true)
{
    global SSOK_ExpenseBusy, SSOK_ExpenseCancel, SSOK_ExpenseReady, SSOK_ExpenseRows
    global SSOK_ExpenseStage, SSOK_ExpenseMode
    SSOK_ExpenseReady := false
    SSOK_ExpenseBusy := true
    try
    {
        if (!SSOK_Expense_Active(target))
            return false
        SSOK_ExpenseStage := "input"
        if (!SSOK_Expense_InputRows(target))
        {
            MsgBox, 48, 간편 지출품의, 입력이 중단되었습니다. 이미 입력된 내용은 유지됩니다.`n다시 자동입력하려면 견적서를 새로 읽어 주세요.
            return false
        }
        if (!includeDetails || SSOK_ExpenseMode = "items" || SSOK_ExpenseMode = "cause")
        {
            SSOK_Expense_Log(SSOK_ExpenseMode = "cause" ? "cause-action-completed" : "items-only-completed")
            return true
        }
        SSOK_ExpenseStage := "overview"
        Sleep, 180
        if (!SSOK_Expense_WriteOverviewOnly(target))
        {
            SSOK_Expense_Log("overview-input-failed")
            ToolTip, 품목 입력은 완료했지만 개요 자동입력에 실패했습니다.
            SetTimer, SSOKExpenseClearTip, -5000
            return false
        }
        SSOK_ExpenseStage := "title"
        Sleep, 80
        if (!SSOK_Expense_WriteTitleOnly(target))
        {
            SSOK_Expense_Log("title-input-failed")
            ToolTip, 품목과 개요 입력은 완료했지만 제목 자동입력에 실패했습니다.
            SetTimer, SSOKExpenseClearTip, -5000
            return false
        }
        SSOK_Expense_Log("input-sequence-completed")
        return true
    }
    finally
    {
        ; 개요/제목 입력이 끝날 때까지 Busy를 유지해 중간 재실행을 차단합니다.
        SSOK_ExpenseBusy := false
        SSOK_ExpenseReady := false
        SSOK_ExpenseStage := ""
    }
}

SSOK_Expense_WriteOverviewOnly(target, textOnly := false)
{
    global SSOK_ExpenseRows, SSOK_ExpenseCancel

    if (!SSOK_Expense_Active(target))
        return false

    total := 0
    businessItem := ""
    for _, row in SSOK_ExpenseRows
    {
        total += row.amount
        if (businessItem = "" && RegExMatch(row.name, "회의비|식비|식대|업무추진비|협의회비|간담회비"))
            businessItem := row.name
    }

    amountNumber := SSOK_Expense_FormatNumber(total)
    amountKorean := SSOK_Expense_NumberToKorean(total)

    itemCount := SSOK_ExpenseRows.Length()
    firstItem := ""

    if (itemCount >= 1)
        firstItem := SSOK_ExpenseRows[1].name
    firstItem := Trim(RegExReplace(firstItem, "\[[^\[\]\r\n]*\]", ""))
    firstItem := RegExReplace(firstItem, "\h{2,}", " ")

    if (itemCount > 1)
        calcText := firstItem . " 외 " . (itemCount - 1) . "건"
    else
        calcText := firstItem

    institution := SSOK_Expense_GetInstitutionName(target)
    if (institution = "")
        institution := "○○○"

    FormatTime, currentYear,, yyyy
    FormatTime, currentMonth,, M
    yearMonth := currentYear . "." . currentMonth . "."

    useBusinessForm := false
    if (businessItem != "")
    {
        MsgBox, 292, 간편 지출품의 - 개요 양식, % "업무추진비 관련 품목이 감지되었습니다.`n`n품목: " . businessItem . "`n`n업무추진비 양식으로 입력할까요?`n예: 협의회 개요 양식`n아니요: 기존 물품 구입 양식`n`n일시·장소·참석인원은 직접 작성해 주세요."
        IfMsgBox, Yes
            useBusinessForm := true
        ; 확인창이 닫힌 뒤 원래 입력 대상의 포커스를 복원합니다.
        if (SSOK_ExpenseCancel || !WinExist("ahk_id " . target))
            return false
        WinActivate, ahk_id %target%
        WinWaitActive, ahk_id %target%,, 2
        if (!SSOK_Expense_Active(target))
            return false
    }

    overviewText := ""
    overviewText .= "1. 관련: " . institution . "-○○○(" . yearMonth . ")(대호 없을시 생략가능)`r`n"
    if (useBusinessForm)
    {
        overviewText .= "2. ○○○ 협의회를 다음과 같이 실시하고자 합니다.`r`n"
        overviewText .= "  가. 목적: ○○○`r`n"
        overviewText .= "  나. 일시: ○○○`r`n"
        overviewText .= "  다. 장소: ○○○`r`n"
        overviewText .= "  라. 참석대상: ○○○ 등 ○명`r`n"
        overviewText .= "  마. 소요예산: 금" . amountNumber . "원(금" . amountKorean . "원)`r`n"
        overviewText .= "  바. 산출내역: 1인당 ○○원 × ○명`r`n"
    }
    else
    {
        overviewText .= "2. ○○○ 관련 물품을 아래와 같이 구입하고자 합니다.`r`n"
        overviewText .= "  가. 용도: `r`n"
        overviewText .= "  나. 소요예산: 금" . amountNumber . "원(금" . amountKorean . "원)`r`n"
        overviewText .= "  다. 품목: " . calcText . "`r`n"
    }
    overviewText .= "`r`n"
    overviewText .= "붙임  지출품의서 1부.  끝."

    if (textOnly)
        return overviewText
    return SSOK_Expense_WriteDetailOnce(target, "overview", overviewText)
}

SSOK_Expense_WriteTitleOnly(target)
{
    if (!SSOK_Expense_Active(target))
        return false

    return SSOK_Expense_WriteDetailOnce(target, "title", "[품의] 000 운영 물품 구입")
}

; ------------------------------------------------------------
; 정수를 한국어 금액 읽기로 변환
; 예: 831770 -> 팔십삼만일천칠백칠십
; ------------------------------------------------------------
SSOK_Expense_NumberToKorean(value)
{
    value := Round(value)

    if (value = 0)
        return "영"

    digitNames := ["", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구"]
    smallUnits := ["", "십", "백", "천"]
    bigUnits := ["", "만", "억", "조", "경"]

    s := value . ""
    result := ""
    groupIndex := 0

    while (StrLen(s) > 0)
    {
        len := StrLen(s)

        if (len > 4)
        {
            group := SubStr(s, len - 3, 4)
            s := SubStr(s, 1, len - 4)
        }
        else
        {
            group := s
            s := ""
        }

        groupValue := group + 0

        if (groupValue != 0)
        {
            groupText := SSOK_Expense_KoreanGroup(groupValue, digitNames, smallUnits)

            if (groupIndex > 0)
                groupText .= bigUnits[groupIndex + 1]

            result := groupText . result
        }

        groupIndex++
    }

    return result
}

SSOK_Expense_KoreanGroup(value, digitNames, smallUnits)
{
    s := value . ""
    len := StrLen(s)
    out := ""

    Loop, %len%
    {
        ch := SubStr(s, A_Index, 1) + 0
        pos := len - A_Index

        if (ch = 0)
            continue

        ; 10, 100, 1000 단위의 '1'은 보통 생략
        if (!(ch = 1 && pos > 0))
            out .= digitNames[ch + 1]

        out .= smallUnits[pos + 1]
    }

    return out
}

SSOK_Expense_FormatNumber(value)
{
    value := Round(value)

    sign := ""
    if (value < 0)
    {
        sign := "-"
        value := Abs(value)
    }

    s := value . ""
    out := ""

    while (StrLen(s) > 3)
    {
        out := "," . SubStr(s, -2) . out
        s := SubStr(s, 1, StrLen(s) - 3)
    }

    return sign . s . out
}

; ------------------------------------------------------------
; 품의등록 화면 상단 기관명 추출
; 예: "품의등록 ( 도담중학교 / A00FAD... )" -> "도담중학교"
; ------------------------------------------------------------
SSOK_Expense_GetInstitutionName(topHwnd)
{
    ; --------------------------------------------------------
    ; 전체 MSAA 트리를 절대 검색하지 않습니다.
    ; 품의등록 제목이 있는 화면 상단 고정 영역 몇 점만 즉시 조회합니다.
    ; --------------------------------------------------------
    WinGetPos, wx, wy, ww, wh, ahk_id %topHwnd%

    if (ww = "" || wh = "" || ww <= 0 || wh <= 0)
        return ""

    ; 품의등록(기관명 / 문서번호) 영역 주변의 고정 상대 위치
    points := []
    points.Push({rx:0.08, ry:0.025})
    points.Push({rx:0.12, ry:0.025})
    points.Push({rx:0.16, ry:0.025})
    points.Push({rx:0.20, ry:0.025})
    points.Push({rx:0.12, ry:0.040})

    for _, p in points
    {
        x := wx + Round(ww * p.rx)
        y := wy + Round(wh * p.ry)

        hit := SSOK_Expense_MSAA_FromPointFast(x, y)
        if !IsObject(hit)
            continue

        ; hit simple child / 객체 자체
        institution := SSOK_Expense_ParseInstitutionText(SSOK_Expense_MSAA_Get(hit.acc, "Name", hit.child))
        if (institution != "")
            return institution

        institution := SSOK_Expense_ParseInstitutionText(SSOK_Expense_MSAA_Get(hit.acc, "Value", hit.child))
        if (institution != "")
            return institution

        institution := SSOK_Expense_ParseInstitutionText(SSOK_Expense_MSAA_Get(hit.acc, "Name", 0))
        if (institution != "")
            return institution

        institution := SSOK_Expense_ParseInstitutionText(SSOK_Expense_MSAA_Get(hit.acc, "Value", 0))
        if (institution != "")
            return institution

        ; 전체 트리가 아니라 현재 지점의 부모만 최대 5단계 확인
        current := hit.acc

        Loop, 5
        {
            try
            {
                parent := current.accParent
            }
            catch
            {
                break
            }

            if !IsObject(parent)
                break

            institution := SSOK_Expense_ParseInstitutionText(SSOK_Expense_MSAA_Get(parent, "Name", 0))
            if (institution != "")
                return institution

            institution := SSOK_Expense_ParseInstitutionText(SSOK_Expense_MSAA_Get(parent, "Value", 0))
            if (institution != "")
                return institution

            current := parent
        }
    }

    return ""
}

SSOK_Expense_ParseInstitutionText(text)
{
    text := Trim(text)

    if (text = "")
        return ""

    ; 예: 품의등록 ( 도담중학교 / A00FAD0102002001 )
    if RegExMatch(text, "품의등록\s*\(\s*([^/()]+?)\s*/", m)
        return Trim(m1)

    return ""
}

; ------------------------------------------------------------
; K-에듀파인 Nexacro Grid 행 수 확인 - MSAA
;
; 진단 결과:
;   0행 -> Name=[선택] 객체 0개
;   1행 -> Name=[선택] 객체 2개
;   2행 -> Name=[선택] 객체 4개
;
; 따라서 아직 입력하지 않은 빈 행에서는:
;   현재 행 수 = 정확히 "선택"인 MSAA 객체 수 / 2
;
; 객체 수가 홀수이면 화면 구조가 예상과 다르다고 보고 -1을 반환합니다.
; ------------------------------------------------------------
SSOK_Expense_CountRows(target)
{
    scan := SSOK_Expense_MSAA_Scan(target, "count")

    if (!scan.ok)
        return -1

    if (Mod(scan.selectCount, 2) != 0)
        return -1

    return Floor(scan.selectCount / 2)
}

; ------------------------------------------------------------
; 부족한 행을 MSAA '행추가' PushButton으로 직접 생성
; 매 행마다 버튼 유효성을 확인하고 실행합니다. 실행 횟수는 실제 행 수와 다를 수 있습니다.
; 좌표 / ImageSearch / Tab 이동을 사용하지 않습니다.
; ------------------------------------------------------------
SSOK_Expense_AddRowsOneClick(target, count)
{
    global SSOK_ExpenseAddButtonCache, SSOK_ExpenseLastError, SSOK_ExpenseRowsAdded
    SSOK_ExpenseRowsAdded := 0
    before := SSOK_Expense_ItemRowSnapshot(target)
    Loop, %count%
    {
        if (!SSOK_Expense_Active(target))
        {
            SSOK_ExpenseLastError := "화면 전환 또는 취소로 행추가를 중단했습니다."
            return false
        }
        ; 클릭 전 일시적인 객체 교체만 복구합니다. 클릭 후 불확실한 결과는 재클릭하지 않습니다.
        if (!SSOK_Expense_MSAA_IsFixedAddButton(SSOK_ExpenseAddButtonCache)
            && !SSOK_Expense_RefreshAddAtKnownPath(target))
        {
            SSOK_ExpenseLastError := "행추가 버튼이 비활성화되었거나 화면이 변경되었습니다. 예산 안내 또는 팝업을 확인해 주세요."
            return false
        }
        if (!SSOK_Expense_Active(target))
            return false
        if (!SSOK_Expense_ClickVisibleAddButton(SSOK_ExpenseAddButtonCache, target))
        {
            SSOK_ExpenseLastError := "행추가 클릭 결과가 불확실하여 중복 클릭을 중단했습니다."
            SSOK_Expense_Log("add-action-uncertain completed=" . SSOK_ExpenseRowsAdded)
            return false
        }
        Sleep, 220
        if (before >= 0)
        {
            after := -1
            Loop, 3
            {
                if (!SSOK_Expense_Active(target))
                    return false
                after := SSOK_Expense_ItemRowSnapshot(target)
                if (after = before + 1)
                    break
                if (after > before + 1)
                    break
                Sleep, 180
            }
            if (after != before + 1)
            {
                SSOK_ExpenseLastError := "행 증가를 확인하지 못해 중단했습니다. 현재 행 수를 확인한 뒤 품의목록 입력하기를 사용해 주세요."
                SSOK_Expense_Log("row-growth-unconfirmed before=" . before . " after=" . after)
                return false
            }
            before := after
        }
        SSOK_ExpenseRowsAdded++
        if (!SSOK_ExpenseRegisterProgressVisible)
            ToolTip, % "행추가 실행 중... " . SSOK_ExpenseRowsAdded . "/" . count
    }
    SSOK_Expense_Log("add-actions-completed=" . SSOK_ExpenseRowsAdded . " rowCountVerified=" . (before >= 0 ? 1 : 0))
    return SSOK_Expense_Active(target)
}

SSOK_Expense_RefreshAddAtKnownPath(target)
{
    global SSOK_ExpenseResolvedRowPath, SSOK_ExpenseAddButtonCache
    if (SSOK_ExpenseResolvedRowPath = "")
        return false
    Loop, 3
    {
        if (!SSOK_Expense_Active(target))
            return false
        Sleep, 180
        root := SSOK_Expense_MSAA_GetEdufineRoot(target, true)
        if (!IsObject(root))
            continue
        candidate := {acc:SSOK_Expense_MSAA_FollowFixedPath(root, SSOK_ExpenseResolvedRowPath),child:0,path:SSOK_ExpenseResolvedRowPath}
        if (SSOK_Expense_MSAA_IsFixedAddButton(candidate))
        {
            SSOK_ExpenseAddButtonCache := candidate
            SSOK_Expense_Log("row-button-refreshed-before-click")
            return true
        }
    }
    return false
}

SSOK_Expense_MSAA_IsFixedAddButton(btn)
{
    if !IsObject(btn)
        return false
    if IsObject(btn.acc)
        return SSOK_Expense_MSAA_Matches(btn.acc, btn.child, "add")
    return SSOK_Expense_MSAA_Matches(btn, 0, "add")
}

; ------------------------------------------------------------
; 확정된 K-에듀파인 MSAA 내부 경로
;
; 2026-09 진단 결과:
; Root class = Chrome_RenderWidgetHostHWND
; Root name  = K-에듀파인 ... _WebDRM[85T]
;
; 고정 경로가 달라지면 표시 중인 접근성 트리에서 이름과 역할로 다시 찾습니다.
; ------------------------------------------------------------
SSOK_Expense_MSAA_PrepareAddButtonOnly(target, force := false)
{
    global SSOK_ExpenseAddButtonCache, SSOK_ExpenseCacheTarget
    global SSOK_ExpenseResolvedRowPath, SSOK_ExpenseLastError
    if (!force && SSOK_ExpenseCacheTarget = target
        && SSOK_Expense_MSAA_IsFixedAddButton(SSOK_ExpenseAddButtonCache))
        return true

    SSOK_ExpenseAddButtonCache := ""
    SSOK_ExpenseCacheTarget := target
    started := A_TickCount
    if (SSOK_ExpenseResolvedRowPath = "")
        SSOK_ExpenseResolvedRowPath := SSOK_Expense_LoadRowPath()
    ; 먼저 저장된 경로를 확인하고, 순서가 바뀌었으면 이름/역할로 재탐색합니다.
    oldPath := "/obj[1]/obj[1]/obj[1]/obj[1]/obj[3]/obj[1]/obj[3]/obj[1]/obj[1]/obj[1]/obj[55]/obj[1]/obj[1]/obj[1]/obj[1]/obj[11]/obj[1]/obj[3]/obj[1]/obj[6]/obj[1]/obj[1]/obj[1]/obj[8]"
    Loop, 5
    {
        if (!SSOK_Expense_Active(target))
            return false
        if (!SSOK_ExpenseRegisterProgressVisible)
            ToolTip, % "K-에듀파인 행추가 버튼 확인 중... (" . A_Index . "/5)"
        root := SSOK_Expense_MSAA_GetEdufineRoot(target, force || A_Index > 1)
        if IsObject(root)
        {
            path := SSOK_ExpenseResolvedRowPath != "" ? SSOK_ExpenseResolvedRowPath : oldPath
            candidate := {acc:SSOK_Expense_MSAA_FollowFixedPath(root, path), child:0, path:path}
            if (SSOK_Expense_MSAA_IsFixedAddButton(candidate))
            {
                SSOK_ExpenseAddButtonCache := candidate
                SSOK_ExpenseResolvedRowPath := path
                SSOK_Expense_SaveRowPath(path)
                SSOK_Expense_Log("button-path-ok elapsedMs=" . (A_TickCount - started))
                return true
            }
            result := SSOK_Expense_MSAA_FindNamed(root, "add", target)
            if (result.ok)
            {
                SSOK_ExpenseAddButtonCache := result.hit
                SSOK_ExpenseResolvedRowPath := result.hit.child = 0 ? result.hit.path : ""
                SSOK_Expense_SaveRowPath(SSOK_ExpenseResolvedRowPath)
                SSOK_Expense_Log("button-search-ok nodes=" . result.nodes . " elapsedMs=" . (A_TickCount - started))
                return true
            }
            SSOK_ExpenseLastError := result.reason
            if (result.HasKey("retryable") && !result.retryable)
                break
        }
        else
            SSOK_ExpenseLastError := "K-에듀파인 접근성 화면을 읽지 못했습니다."
        ; 재부팅 직후 브라우저가 접근성 트리를 준비할 시간을 줍니다.
        if (A_Index < 5)
            Sleep, % 600 * A_Index
    }
    SSOK_Expense_Log("button-not-found: " . SSOK_ExpenseLastError)
    return false
}

SSOK_Expense_MSAA_IsFixedTitleText(obj)
{
    return SSOK_Expense_MSAA_Usable(obj, 0, true)
        && SSOK_Expense_MSAA_Get(obj, "Role", 0) = 42
}


SSOK_Expense_MSAA_IsFixedOverviewText(obj)
{
    return SSOK_Expense_MSAA_Usable(obj, 0, true)
        && SSOK_Expense_MSAA_Get(obj, "Role", 0) = 42
}

; 현재 대상 창의 표시 중인 Chrome renderer root를 찾습니다.
; 전체 접근성 트리는 순회하지 않습니다.
SSOK_Expense_MSAA_GetEdufineRoot(target, force := false)
{
    global SSOK_ExpenseEdufineRootHwnd, SSOK_ExpenseRootTarget
    global SSOK_ExpenseMSAAWindows
    if (!force && SSOK_ExpenseRootTarget = target && SSOK_ExpenseEdufineRootHwnd
        && DllCall("IsWindow", "Ptr", SSOK_ExpenseEdufineRootHwnd)
        && DllCall("IsChild", "Ptr", target, "Ptr", SSOK_ExpenseEdufineRootHwnd))
    {
        root := SSOK_Expense_MSAA_FromWindow(SSOK_ExpenseEdufineRootHwnd, -4)
        if IsObject(root)
            return root
    }
    SSOK_ExpenseEdufineRootHwnd := 0
    SSOK_ExpenseRootTarget := target
    SSOK_ExpenseMSAAWindows := []
    cb := RegisterCallback("SSOK_Expense_MSAA_EnumChildCB", "Fast", 2)
    DllCall("EnumChildWindows", "Ptr", target, "Ptr", cb, "Ptr", 0)
    DllCall("GlobalFree", "Ptr", cb)
    WinGetTitle, windowTitle, ahk_id %target%
    for _, hwnd in SSOK_ExpenseMSAAWindows
    {
        WinGetClass, cls, ahk_id %hwnd%
        if (cls != "Chrome_RenderWidgetHostHWND" || !DllCall("IsWindowVisible", "Ptr", hwnd))
            continue
        root := SSOK_Expense_MSAA_FromWindow(hwnd, -4)
        if !IsObject(root)
            continue
        name := SSOK_Expense_MSAA_Get(root, "Name", 0)
        ; WebDRM 접미사는 세션에 따라 없어질 수 있으므로 필수 조건으로 쓰지 않습니다.
        if (InStr(name, "에듀파인") || (name = "" && InStr(windowTitle, "에듀파인")))
        {
            SSOK_ExpenseEdufineRootHwnd := hwnd
            return root
        }
    }
    return ""
}

; /obj[1]/obj[3]... 경로를 그대로 따라감.
; 각 단계에서 AccessibleChildren 한 번만 호출합니다.
SSOK_Expense_MSAA_FollowFixedPath(root, path)
{
    current := root
    pos := 1

    while (pos := RegExMatch(path, "/obj\[(\d+)\]", m, pos))
    {
        idx := m1 + 0
        children := SSOK_Expense_MSAA_GetChildren(current)

        if !IsObject(children)
            return ""

        if (idx < 1 || idx > children.Length())
            return ""

        item := children[idx]

        if (item.kind != 2)
            return ""

        current := item.acc
        pos += StrLen(m)
    }

    return current
}

SSOK_Expense_MSAA_FromPointFast(x, y)
{
    VarSetCapacity(varChild, 8 + 2*A_PtrSize, 0)
    pt := (y << 32) | (x & 0xFFFFFFFF)

    hr := DllCall("oleacc\AccessibleObjectFromPoint", "Int64", pt, "PtrP", pAcc, "Ptr", &varChild, "UInt")

    if (hr != 0 || !pAcc)
        return ""

    try
    {
        acc := ComObjEnwrap(9, pAcc, 1)
    }
    catch
    {
        return ""
    }

    child := NumGet(varChild, 8, "Int")
    return {acc:acc, child:child}
}

; ------------------------------------------------------------
; 현재 활성 Edge/K-에듀파인 창과 모든 자식 HWND의
; OBJID_CLIENT MSAA 트리를 AccessibleChildren()으로 순회합니다.
;
; mode="count" : Name이 정확히 "선택"인 객체 개수 계산
; ------------------------------------------------------------
SSOK_Expense_MSAA_Scan(topHwnd, mode := "count")
{
    global SSOK_ExpenseMSAAWindows

    SSOK_ExpenseMSAAWindows := []
    SSOK_ExpenseMSAAWindows.Push(topHwnd)

    cb := RegisterCallback("SSOK_Expense_MSAA_EnumChildCB", "Fast", 2)
    DllCall("EnumChildWindows", "Ptr", topHwnd, "Ptr", cb, "Ptr", 0)
    DllCall("GlobalFree", "Ptr", cb)

    state := {nodes:0, limit:20000, selectCount:0, roots:0}

    for _, hwnd in SSOK_ExpenseMSAAWindows
    {
        root := SSOK_Expense_MSAA_FromWindow(hwnd, -4)
        if !IsObject(root)
            continue

        state.roots++
        SSOK_Expense_MSAA_WalkCount(root, 0, state)

        if (state.nodes > state.limit)
            break
    }

    return {ok:(state.roots > 0), selectCount:state.selectCount, nodes:state.nodes}
}

SSOK_Expense_MSAA_WalkCount(acc, depth, state)
{
    if (depth > 45 || state.nodes > state.limit)
        return

    state.nodes++

    name := Trim(SSOK_Expense_MSAA_Get(acc, "Name", 0))
    if (name = "선택")
        state.selectCount++

    children := SSOK_Expense_MSAA_GetChildren(acc)
    if !IsObject(children)
        return

    for _, item in children
    {
        if (state.nodes > state.limit)
            return

        if (item.kind = 1)
        {
            state.nodes++
            cName := Trim(SSOK_Expense_MSAA_Get(acc, "Name", item.id))

            if (cName = "선택")
                state.selectCount++
        }
        else if (item.kind = 2)
        {
            SSOK_Expense_MSAA_WalkCount(item.acc, depth + 1, state)
        }
    }
}

; ------------------------------------------------------------
; Name에 "행추가"가 포함되고 Role=PushButton(43)인 객체 자동검색
; ------------------------------------------------------------

SSOK_Expense_MSAA_WalkFindButton(acc, depth, state)
{
    if (depth > 45)
        return ""

    state.nodes++
    if (state.nodes > state.limit)
        return ""

    name := Trim(SSOK_Expense_MSAA_Get(acc, "Name", 0))
    role := SSOK_Expense_MSAA_Get(acc, "Role", 0)

    if (InStr(name, "행추가") && role = 43)
        return {acc:acc, child:0}

    children := SSOK_Expense_MSAA_GetChildren(acc)
    if !IsObject(children)
        return ""

    for _, item in children
    {
        if (item.kind = 1)
        {
            state.nodes++
            if (state.nodes > state.limit)
                return ""

            cName := Trim(SSOK_Expense_MSAA_Get(acc, "Name", item.id))
            cRole := SSOK_Expense_MSAA_Get(acc, "Role", item.id)

            if (InStr(cName, "행추가") && cRole = 43)
                return {acc:acc, child:item.id}
        }
        else if (item.kind = 2)
        {
            found := SSOK_Expense_MSAA_WalkFindButton(item.acc, depth + 1, state)

            if IsObject(found)
                return found
        }
    }

    return ""
}

SSOK_Expense_MSAA_EnumChildCB(hwnd, lParam)
{
    global SSOK_ExpenseMSAAWindows
    SSOK_ExpenseMSAAWindows.Push(hwnd)
    return 1
}

SSOK_Expense_MSAA_FromWindow(hwnd, objid)
{
    VarSetCapacity(iid, 16, 0)
    hr := DllCall("ole32\CLSIDFromString", "WStr", "{618736E0-3C3D-11CF-810C-00AA00389B71}", "Ptr", &iid, "Int")

    if (hr != 0)
        return ""

    pAcc := 0
    hr := DllCall("oleacc\AccessibleObjectFromWindow", "Ptr", hwnd, "UInt", objid, "Ptr", &iid, "PtrP", pAcc, "UInt")

    if (hr != 0 || !pAcc)
        return ""

    try
    {
        return ComObjEnwrap(9, pAcc, 1)
    }
    catch
    {
        return ""
    }
}

SSOK_Expense_MSAA_GetChildren(acc)
{
    try
    {
        count := acc.accChildCount
    }
    catch
    {
        return ""
    }

    arr := []

    if (count <= 0)
        return arr

    vsize := 8 + 2*A_PtrSize
    VarSetCapacity(buf, count * vsize, 0)

    got := 0
    hr := DllCall("oleacc\AccessibleChildren", "Ptr", ComObjValue(acc), "Int", 0, "Int", count, "Ptr", &buf, "IntP", got, "UInt")

    if ((hr != 0 && hr != 1) || got <= 0)
        return arr

    Loop, %got%
    {
        off := (A_Index - 1) * vsize
        vt := NumGet(buf, off, "UShort")

        if (vt = 3)
        {
            cid := NumGet(buf, off + 8, "Int")
            arr.Push({kind:1, id:cid})
        }
        else if (vt = 9)
        {
            pDisp := NumGet(buf, off + 8, "Ptr")

            if (pDisp)
            {
                childAcc := SSOK_Expense_MSAA_QueryAccessible(pDisp)
                ObjRelease(pDisp)

                if IsObject(childAcc)
                    arr.Push({kind:2, acc:childAcc})
            }
        }
    }

    return arr
}

SSOK_Expense_MSAA_QueryAccessible(pDisp)
{
    try
    {
        pAcc := ComObjQuery(pDisp, "{618736E0-3C3D-11CF-810C-00AA00389B71}")

        if (!pAcc)
            return ""

        return ComObj(9, pAcc, 1)
    }
    catch
    {
        return ""
    }
}

SSOK_Expense_MSAA_Get(acc, prop, child)
{
    try
    {
        if (prop = "Name")
            return acc.accName(child)

        if (prop = "Value")
            return acc.accValue(child)

        if (prop = "Role")
            return acc.accRole(child)

        if (prop = "Action")
            return acc.accDefaultAction(child)

        if (prop = "State")
            return acc.accState(child)
    }
    catch
    {
        return ""
    }

    return ""
}

SSOK_Expense_MSAA_DoAction(btn)
{
    try
    {
        btn.acc.accDoDefaultAction(btn.child)
        return true
    }
    catch
    {
        return false
    }
}

SSOK_Expense_Active(target)
{
    global SSOK_ExpenseCancel
    return !SSOK_ExpenseCancel && WinActive("ahk_id " . target)
}

SSOK_Expense_Tab(target, count := 1)
{
    Loop, %count%
    {
        if (!SSOK_Expense_Active(target))
            return false

        ; Nexacro가 이전 셀 값을 확정한 후 다음 셀로 이동하도록 여유를 둠
        SendInput, {Tab}
        Sleep, 70
    }
    return SSOK_Expense_Active(target)
}

SSOK_Expense_Unit(target, mode := "all")
{
    if (!SSOK_Expense_Active(target))
        return false

    ; 원행목록은 첫 항목이 '개', 품의는 '선택' 다음 항목이 '개'입니다.
    SendInput, {Home}
    Sleep, 55
    if (mode != "cause")
    {
        if (!SSOK_Expense_Active(target))
            return false
        SendInput, {Down}
    }
    Sleep, 80
    return SSOK_Expense_Active(target)
}

SSOK_Expense_Field(value, target, unit := false)
{
    if (!SSOK_Expense_Active(target))
        return false

    if (unit)
    {
        SendInput, {Home}
        Sleep, 30
        SendInput, {Text}개
    }
    else if (value = "")
    {
        SendInput, ^a
        Sleep, 18
        SendInput, {Delete}
    }
    else
    {
        Clipboard := ""
        Clipboard := value . ""
        ClipWait, 0.5

        if (ErrorLevel || !SSOK_Expense_Active(target))
            return false

        SendInput, ^a
        Sleep, 18
        SendInput, ^v
    }

    ; 긴 견적서에서 붙여넣기/셀 확정이 끝나기 전에 Tab이 들어가는 것을 방지
    Sleep, 90
    return SSOK_Expense_Active(target)
}

; Session-independent discovery. Logs contain stages/counts only, not quotation/form contents.
SSOK_Expense_Log(message)
{
    FormatTime, stamp,, yyyy-MM-dd HH:mm:ss
    path := A_ScriptDir . "\ssok_expense_diagnostic.log"
    FileGetSize, bytes, %path%
    if (bytes > 262144)
        FileDelete, %path%
    FileAppend, % stamp . " " . message . "`r`n", %path%, UTF-8
}

SSOK_Expense_MSAA_Usable(acc, child, editable := false)
{
    if !IsObject(acc)
        return false
    state := SSOK_Expense_MSAA_Get(acc, "State", child)
    mask := editable ? 0x8001 : 0x18001 ; offscreen edit fields may receive focus and scroll into view
    if (state = "" || (state & mask))
        return false
    return !(editable && (state & 0x40)) ; readonly
}

SSOK_Expense_MSAA_Matches(acc, child, kind)
{
    if (!SSOK_Expense_MSAA_Usable(acc, child, kind != "add"))
        return false
    role := SSOK_Expense_MSAA_Get(acc, "Role", child)
    name := RegExReplace(SSOK_Expense_MSAA_Get(acc, "Name", child), "[\s\x{00A0}:：*]", "")
    if (kind = "add")
        return role = 43 && RegExMatch(name, "^(행추가|행추가버튼)(\(.*\))?$")
    if (role != 42)
        return false
    if (kind = "title")
        return RegExMatch(name, "^(제목|품의제목|문서제목)(입력)?$")
    return RegExMatch(name, "^(개요|품의개요)(입력)?$")
}

SSOK_Expense_MSAA_FindNamed(root, kind, target := 0)
{
    state := {nodes:0, limit:30000, deadline:A_TickCount + 18000, hits:[], stopped:false, target:target, stack:[]}
    SSOK_Expense_MSAA_WalkNamed(root, 0, "", kind, state)
    n := state.hits.Length()
    ; 모든 후보를 읽기 전에 선택하면 뒤에 있는 품목 버튼을 놓치므로 끝까지 수집합니다.
    if (state.stopped)
    {
        if (kind = "add")
            SSOK_Expense_MSAA_ChooseItemButton(state.hits) ; diagnostics only; incomplete scans never click
        SSOK_Expense_Log("search-incomplete kind=" . kind . " nodes=" . state.nodes . " candidates=" . n)
        return {ok:false, retryable:true, nodes:state.nodes, reason:"화면 탐색이 중단되거나 제한 시간을 초과했습니다."}
    }
    if (kind = "add")
    {
        result := SSOK_Expense_MSAA_ChooseItemButton(state.hits)
        result.nodes := state.nodes
        return result
    }
    if (n != 1)
        return {ok:false, nodes:state.nodes, reason:(n ? "입력란을 하나로 구분하지 못했습니다." : "표시 중인 대상 요소를 찾지 못했습니다.")}
    return {ok:true, hit:state.hits[1], nodes:state.nodes}
}

SSOK_Expense_MSAA_WalkNamed(acc, depth, path, kind, state)
{
    if (state.stopped)
        return
    if (depth > 160 || state.nodes >= state.limit || A_TickCount > state.deadline
        || (state.target && !SSOK_Expense_Active(state.target)))
    {
        state.stopped := true
        return
    }
    ; 같은 COM 객체가 여러 경로로 노출되어도 한 번만 읽습니다.
    identity := SSOK_Expense_MSAA_Identity({acc:acc, child:0})
    if (identity != "")
    {
        if (state.seen.HasKey(identity))
        {
            state.duplicates++
            return
        }
        state.seen[identity] := acc
    }
    state.nodes++
    status := SSOK_Expense_MSAA_Get(acc, "State", 0)
    if (status != "" && (status & 0x8000))
        return
    frame := {path:path, mask:0, hits:[]}
    state.stack.Push(frame)
    SSOK_Expense_MSAA_RecordNode(acc, 0, path, kind, state)
    ; 이름이 붙은 컨테이너도 자식을 조사합니다. 헤더나 동일 버튼의 노출이 있을 수 있습니다.
    children := SSOK_Expense_MSAA_GetChildren(acc)
    for index, item in children
    {
        if (state.stopped)
            break
        if (item.kind = 2)
            SSOK_Expense_MSAA_WalkNamed(item.acc, depth + 1, path . "/obj[" . index . "]", kind, state)
        else
        {
            state.nodes++
            if (state.nodes >= state.limit || A_TickCount > state.deadline
                || (state.target && !SSOK_Expense_Active(state.target)))
            {
                state.stopped := true
                break
            }
            SSOK_Expense_MSAA_RecordNode(acc, item.id, path, kind, state)
        }
    }
    state.stack.Pop()
}

SSOK_Expense_MSAA_ResolveField(target, kind)
{
    global SSOK_ExpenseResolvedRowPath
    root := SSOK_Expense_MSAA_GetEdufineRoot(target, false)
    if !IsObject(root)
        return ""
    ; 행추가와 같은 품의 폼을 기준으로 제목/개요의 상대 경로를 다시 계산합니다.
    ; 재로그인으로 상위 obj[55], obj[11] 번호가 바뀌어도 따라갑니다.
    suffix := "/obj[6]/obj[1]/obj[1]/obj[1]/obj[8]"
    if (SubStr(SSOK_ExpenseResolvedRowPath, 1 - StrLen(suffix)) = suffix)
    {
        prefix := SubStr(SSOK_ExpenseResolvedRowPath, 1, StrLen(SSOK_ExpenseResolvedRowPath) - StrLen(suffix))
        tail := "/obj[1]/obj[1]/obj[1]/obj[1]/obj["
        title := SSOK_Expense_MSAA_FollowFixedPath(root, prefix . tail . "17]/obj[1]")
        overview := SSOK_Expense_MSAA_FollowFixedPath(root, prefix . tail . "18]/obj[1]/obj[1]")
        if (SSOK_Expense_MSAA_IsFixedTitleText(title) && SSOK_Expense_MSAA_IsFixedOverviewText(overview))
        {
            obj := kind = "title" ? title : overview
            ; 명시적인 다른 필드 이름이 있으면 상대 위치만 믿고 입력하지 않습니다.
            name := Trim(SSOK_Expense_MSAA_Get(obj, "Name", 0))
            if (name = "" || SSOK_Expense_MSAA_Matches(obj, 0, kind))
                return {acc:obj, child:0}
        }
    }
    result := SSOK_Expense_MSAA_FindNamed(root, kind, target)
    SSOK_Expense_Log(kind . (result.ok ? "-search-ok" : "-search-failed"))
    return result.ok ? result.hit : ""
}

SSOK_Expense_MSAA_FocusField(field, target)
{
    if (!IsObject(field) || !SSOK_Expense_Active(target)
        || !SSOK_Expense_MSAA_Usable(field.acc, field.child, true))
        return false
    try
        field.acc.accSelect(1, field.child)
    Sleep, 70
    state := SSOK_Expense_MSAA_Get(field.acc, "State", field.child)
    if (!(state & 4))
    {
        if (!SSOK_Expense_Active(target) || !SSOK_Expense_MSAA_DoAction(field))
            return false
        Sleep, 70
        state := SSOK_Expense_MSAA_Get(field.acc, "State", field.child)
    }
    ; 포커스가 확인되지 않으면 Ctrl+A/Ctrl+V를 보내지 않습니다.
    if (!(state & 4))
        SSOK_Expense_Log("field-focus-not-confirmed")
    return (state & 4) && SSOK_Expense_Active(target)
}
; Collect nearby table headers alongside candidates in one traversal.
SSOK_Expense_MSAA_RecordNode(acc, child, path, kind, state)
{
    if (kind = "add")
    {
        status := SSOK_Expense_MSAA_Get(acc, "State", child)
        if (status != "" && !(status & 0x8000))
        {
            bit := SSOK_Expense_MSAA_ItemHeaderBit(SSOK_Expense_MSAA_Get(acc, "Name", child))
            if (bit)
            {
                for _, frame in state.stack
                    frame.mask |= bit
            }
        }
    }
    if (!SSOK_Expense_MSAA_Matches(acc, child, kind))
        return
    hit := {acc:acc, child:child, path:path, contexts:[]}
    if (kind = "add")
    {
        ; Only local containers count as evidence; not an entire page with unrelated tables.
        first := Max(1, state.stack.Length() - 8)
        for index, frame in state.stack
        {
            if (index < first)
                continue
            hit.contexts.Push(frame)
            ; Store lightweight identities, not hit objects (avoid cyclic COM references).
            frame.hits.Push({acc:acc, child:child, path:path})
        }
    }
    state.hits.Push(hit)
}

SSOK_Expense_MSAA_ItemHeaderBit(name)
{
    name := RegExReplace(name, "[\s\x{00A0}:：*]", "")
    name := RegExReplace(name, "\((원|필수)\)$", "")

    ; 구형/신형 K-에듀파인 물품내역 머리글을 모두 인정합니다.
    if (name = "내용" || name = "품목명" || name = "품명")
        return 1
    if (name = "규격")
        return 2
    if (name = "수량")
        return 4
    if (name = "단위")
        return 8
    if (name = "예상단가" || name = "단가")
        return 16
    if (name = "예상금액" || name = "금액")
        return 32
    if (name = "조달수수료")
        return 64
    if (name = "용도(적요)" || name = "용도" || name = "적요")
        return 128
    return 0
}

SSOK_Expense_MSAA_IsItemHeaderMask(mask)
{
    ; 품명 + 수량 + 단가가 보이고, 규격/단위/금액 중 하나 이상이 함께 있으면
    ; 물품내역 표로 판단합니다. 조달수수료/용도는 존재 여부와 무관합니다.
    return (mask & 21) = 21 && (mask & 42)
}

SSOK_Expense_MSAA_Identity(hit)
{
    ; Compare COM identity, not the language wrapper's memory address.
    try
    {
        ptr := ComObjQuery(hit.acc, "{00000000-0000-0000-C000-000000000046}")
        if (ptr)
        {
            key := ptr . ":" . hit.child
            ObjRelease(ptr)
            return key
        }
    }
    return ""
}

SSOK_Expense_MSAA_ButtonRect(hit)
{
    ; Geometry is read only to identify duplicate accessibility representations, never for clicking.
    try
    {
        VarSetCapacity(x, 4, 0), VarSetCapacity(y, 4, 0)
        VarSetCapacity(w, 4, 0), VarSetCapacity(h, 4, 0)
        hit.acc.accLocation(ComObj(0x4003, &x), ComObj(0x4003, &y)
            , ComObj(0x4003, &w), ComObj(0x4003, &h), hit.child)
        x := NumGet(x, 0, "Int"), y := NumGet(y, 0, "Int")
        w := NumGet(w, 0, "Int"), h := NumGet(h, 0, "Int")
        if (w > 0 && h > 0)
            return x . "," . y . "," . w . "," . h
    }
    return ""
}

SSOK_Expense_MSAA_UniqueButtons(hits, useRect := false)
{
    out := [], identities := {}, rectangles := {}
    for _, hit in hits
    {
        key := SSOK_Expense_MSAA_Identity(hit)
        rect := useRect ? SSOK_Expense_MSAA_ButtonRect(hit) : ""
        duplicate := (key != "" && identities.HasKey(key)) || (rect != "" && rectangles.HasKey(rect))
        if (key != "")
            identities[key] := true
        if (rect != "")
            rectangles[rect] := true
        if (!duplicate)
            out.Push(hit)
    }
    return out
}

SSOK_Expense_MSAA_ChooseItemButton(hits)
{
    eligible := []
    for index, hit in hits
    {
        matched := false, mask := 0
        ; Use the smallest ancestor containing the item columns and only one physical button.
        Loop, % hit.contexts.Length()
        {
            frame := hit.contexts[hit.contexts.Length() - A_Index + 1]
            mask |= frame.mask
            if (SSOK_Expense_MSAA_IsItemHeaderMask(frame.mask)
                && SSOK_Expense_MSAA_UniqueButtons(frame.hits, true).Length() = 1)
            {
                matched := true
                break
            }
        }
        if (matched)
            eligible.Push(hit)
        SSOK_Expense_Log("button-candidate=" . index . " path=" . hit.path . " child=" . hit.child
            . " itemHeaders=" . mask . " itemContext=" . (matched ? 1 : 0))
    }
    ; Rectangle deduplication is restricted to candidates independently tied to the item table.
    chosen := SSOK_Expense_MSAA_UniqueButtons(eligible, true)
    allUnique := SSOK_Expense_MSAA_UniqueButtons(hits)
    SSOK_Expense_Log("button-candidates=" . hits.Length() . " identities=" . allUnique.Length() . " itemButtons=" . chosen.Length())
    if (chosen.Length() = 1)
        return {ok:true, hit:SSOK_Expense_MSAA_PreferRowPath(chosen[1], eligible)}
    ; Retain compatibility with screens exposing only one named button and no header names.
    if (allUnique.Length() = 1)
        return {ok:true, hit:SSOK_Expense_MSAA_PreferRowPath(allUnique[1], hits)}
    return {ok:false, retryable:!hits.Length(), reason:(hits.Length() ? "행추가 후보 중 품목 표의 버튼을 구분하지 못했습니다. 진단 기록에 후보 경로를 남겼습니다." : "표시 중인 행추가 버튼을 찾지 못했습니다.")}
}
SSOK_Expense_MSAA_PreferRowPath(selected, aliases)
{
    ; Preserve the known item-form relative path when the same button has several representations.
    suffix := "/obj[6]/obj[1]/obj[1]/obj[1]/obj[8]"
    key := SSOK_Expense_MSAA_Identity(selected)
    rect := SSOK_Expense_MSAA_ButtonRect(selected)
    for _, hit in aliases
    {
        if (hit.child != 0 || SubStr(hit.path, 1 - StrLen(suffix)) != suffix)
            continue
        if ((key != "" && key = SSOK_Expense_MSAA_Identity(hit))
            || (rect != "" && rect = SSOK_Expense_MSAA_ButtonRect(hit)))
            return hit
    }
    return selected
}
SSOK_Expense_PathCacheFile()
{
    global SSOK_ConfigDir, SSOK_IniFile
    static migrated := false

    ; 지출품의 전용 별도 INI를 만들지 않고 SSOK 공용 ssok.ini를 사용합니다.
    if (SSOK_IniFile != "")
        file := SSOK_IniFile
    else
    {
        dir := SSOK_ConfigDir != "" ? SSOK_ConfigDir : A_ScriptDir
        file := dir . "\ssok.ini"
    }

    ; 예전 ssok_expense_path.ini가 있으면 최초 1회 기존 캐시를 ssok.ini로 옮깁니다.
    ; 기존 파일은 안전을 위해 자동 삭제하지 않습니다.
    if (!migrated)
    {
        migrated := true
        SSOK_Expense_MigratePathCacheToMainIni(file)
    }

    return file
}

SSOK_Expense_MigratePathCacheToMainIni(mainFile)
{
    global SSOK_ConfigDir

    dir := SSOK_ConfigDir != "" ? SSOK_ConfigDir : A_ScriptDir
    oldFile := dir . "\ssok_expense_path.ini"

    if (!FileExist(oldFile) || oldFile = mainFile)
        return

    keys := ["RowPath", "TotalLabelX", "TotalLabelY", "TotalLabelW", "TotalLabelH"]

    for _, key in keys
    {
        ; ssok.ini에 이미 값이 있으면 기존 값을 우선합니다.
        IniRead, current, %mainFile%, ExpenseMSAA, %key%, ERROR
        if (current != "ERROR" && current != "")
            continue

        IniRead, oldValue, %oldFile%, ExpenseMSAA, %key%, ERROR
        if (oldValue = "ERROR" || oldValue = "")
            continue

        ; RowPath는 형식까지 검증하고, 좌표값은 숫자만 옮깁니다.
        if (key = "RowPath")
        {
            if (!SSOK_Expense_IsRowPath(oldValue))
                continue
        }
        else if !RegExMatch(oldValue, "^-?\d+(?:\.\d+)?$")
            continue

        IniWrite, %oldValue%, %mainFile%, ExpenseMSAA, %key%
    }
}

SSOK_Expense_IsRowPath(path)
{
    return StrLen(path) <= 2048 && RegExMatch(path, "^(?:/obj\[[1-9]\d*\]){1,70}$")
}

SSOK_Expense_LoadRowPath()
{
    file := SSOK_Expense_PathCacheFile()
    IniRead, path, %file%, ExpenseMSAA, RowPath, ERROR
    return SSOK_Expense_IsRowPath(path) ? path : ""
}

SSOK_Expense_SaveRowPath(path)
{
    if (!SSOK_Expense_IsRowPath(path))
        return false
    file := SSOK_Expense_PathCacheFile()
    ; 쓰기 권한이 없더라도 메모리 경로로 계속 동작합니다.
    ; 저장된 경로는 클릭 전에 현재 화면의 버튼 이름/역할/상태로 다시 검증합니다.
    IniRead, saved, %file%, ExpenseMSAA, RowPath, ERROR
    if (saved = path)
        return true
    IniWrite, %path%, %file%, ExpenseMSAA, RowPath
    return !ErrorLevel
}

SSOK_Expense_RowFields(row, mode)
{
    fields := [row.name, row.spec, row.qty, "개", row.price, row.amount]
    if (mode = "cause")
    {
        fields.Push(row.HasKey("procurementFee") ? row.procurementFee : "")
        fields.Push(row.HasKey("purpose") ? row.purpose : "")
    }
    return fields
}

SSOK_Expense_InputRows(target)
{
    global SSOK_ExpenseRows, SSOK_ExpenseMode
    saved := ClipboardAll
    ; 시작 시 선택한 메뉴를 고정: 품의 6칸, 원행 8칸.
    mode := SSOK_ExpenseMode
    try
    {
        for i, row in SSOK_ExpenseRows
        {
            fields := SSOK_Expense_RowFields(row, mode)
            for column, value in fields
            {
                if (column = 4)
                    ok := SSOK_Expense_Unit(target, mode)
                else
                    ok := SSOK_Expense_Field(value, target)
                if (!ok)
                    return false
                ; 품의 화면은 금액 뒤 두 Tab 위치를 건너야 다음 행 품명입니다.
                ; 원행목록은 용도(적요)에서 다음 행 품명까지 Tab 2회입니다.
                ; 건너가는 위치에는 값을 쓰거나 지우지 않습니다.
                if (column < fields.Length())
                {
                    if (!SSOK_Expense_Tab(target))
                        return false
                }
                else if (i < SSOK_ExpenseRows.Length())
                {
                    if (!SSOK_Expense_Tab(target, mode = "cause" ? 2 : 3))
                        return false
                }
            }
            if (i < SSOK_ExpenseRows.Length())
                Sleep, 85
        }
        return SSOK_Expense_Active(target)
    }
    finally
    {
        Clipboard := saved
        saved := ""
    }
}

SSOK_Expense_ResetRegistration()
{
    global SSOK_ExpenseMode, SSOK_ExpenseDetailSent, SSOK_ExpensePendingAdd
    SSOK_ExpensePendingAdd := ""
    ; 새 견적서 확인을 시작할 때만 1회 입력 기록을 초기화합니다.
    SSOK_ExpenseMode := "all"
    SSOK_ExpenseDetailSent := {}
}

SSOK_Expense_Arm(mode)
{
    global SSOK_ExpenseMode, SSOK_ExpenseReady, SSOK_ExpenseStage

    if (mode = "items")
        SSOK_ExpenseMode := "items"
    else if (mode = "cause")
        SSOK_ExpenseMode := "cause"
    else
        SSOK_ExpenseMode := "all"

    SSOK_ExpenseReady := true
    SSOK_ExpenseStage := SSOK_ExpenseMode
    Gui, SSOKExpense:Destroy

    ; 작은 ToolTip 대신 큰 중앙 안내창을 3초 표시
    SSOK_Expense_ShowModeNotice(SSOK_ExpenseMode)
}


; ------------------------------------------------------------
; 등록 방식 선택 후 안내
; - 큰 글씨
; - 가운데 정렬
; - 화면 중앙
; - 2초 후 자동 종료
; ------------------------------------------------------------
SSOK_Expense_ShowModeNotice(mode)
{
    Gui, SSOKExpenseModeNotice:Destroy
    Gui, SSOKExpenseModeNotice:+AlwaysOnTop -Caption +ToolWindow +Border
    Gui, SSOKExpenseModeNotice:Color, FFFBEA
    Gui, SSOKExpenseModeNotice:Margin, 18, 16
    Gui, SSOKExpenseModeNotice:Font, s14 Bold, Malgun Gothic

    if (mode = "items" || mode = "cause")
    {
        ; 한 Text 안의 `n 대신 두 개의 Text 컨트롤로 확실하게 2줄 표시
        Gui, SSOKExpenseModeNotice:Add, Text, w720 h36 Center c222222, 먼저 품목내역에서 행추가로 빈 칸을 만든 후
        Gui, SSOKExpenseModeNotice:Add, Text, y+2 w720 h36 Center c222222, Win + 1을 다시 눌러 주세요
    }
    else
    {
        noticeText := "K에듀파인 품목등록 창에서`n"
        noticeText .= "예산내역을 선택 후`n"
        noticeText .= "다시 WIN + 1 을 눌러주세요"

        Gui, SSOKExpenseModeNotice:Add, Text, w720 h100 +0x200 Center c222222, %noticeText%
    }

    Gui, SSOKExpenseModeNotice:Show, AutoSize Center NoActivate
    SetTimer, SSOKExpenseModeNoticeClose, -3000
}

SSOKExpenseModeNoticeClose:
    Gui, SSOKExpenseModeNotice:Destroy
return

SSOKExpenseBudgetNoticeClose:
    Gui, SSOKExpenseBudgetNotice:Destroy
return

SSOK_Expense_DetailIsEmpty(field)
{
    if (!IsObject(field) || !IsObject(field.acc))
        return false
    try
    {
        value := field.acc.accValue(field.child)
        return StrLen(Trim(value, " `t`r`n" . Chr(160))) = 0
    }
    catch
        return false
}
SSOK_Expense_WriteDetailOnce(target, kind, value)
{
    global SSOK_ExpenseMode, SSOK_ExpenseDetailSent
    if (!SSOK_Expense_Active(target) || SSOK_ExpenseMode = "items")
        return false
    if (!IsObject(SSOK_ExpenseDetailSent))
        SSOK_ExpenseDetailSent := {}
    if (SSOK_ExpenseDetailSent.HasKey(kind))
    {
        SSOK_Expense_Log("detail-skip-already-sent kind=" . kind)
        return true
    }
    field := SSOK_Expense_MSAA_ResolveField(target, kind)
    if (!IsObject(field))
        return false
    ; 읽기 실패를 빈칸으로 간주하지 않습니다. 기존 내용은 그대로 보존합니다.
    if (!SSOK_Expense_DetailIsEmpty(field))
    {
        SSOK_ExpenseDetailSent[kind] := true
        SSOK_Expense_Log("detail-skip-existing-or-unreadable kind=" . kind)
        return true
    }
    if (!SSOK_Expense_MSAA_FocusField(field, target))
        return false
    ; 포커스를 얻는 동안 값이 바뀌었을 수 있어 붙여넣기 직전에 다시 확인합니다.
    if (!SSOK_Expense_DetailIsEmpty(field))
    {
        SSOK_ExpenseDetailSent[kind] := true
        SSOK_Expense_Log("detail-skip-changed kind=" . kind)
        return true
    }
    ; 화면 값의 공백 여부와 무관하게 한번 시도한 개요/제목은 재입력하지 않습니다.
    ; 전부 삭제하거나 수정한 사용자 내용을 그대로 유지합니다.
    SSOK_ExpenseDetailSent[kind] := true
    ok := SSOK_Expense_PasteDetailText(target, value)
    SSOK_Expense_Log("detail-paste-once kind=" . kind . " completed=" . (ok ? 1 : 0))
    return ok
}

SSOK_Expense_PasteDetailText(target, value, leaveField := true)
{
    saved := ClipboardAll
    try
    {
        Clipboard := ""
        Clipboard := value
        ClipWait, 0.3
        if (ErrorLevel || !SSOK_Expense_Active(target))
            return false
        SendInput, ^a
        Sleep, 20
        if (!SSOK_Expense_Active(target))
            return false
        SendInput, ^v
        Sleep, 120
        if (!SSOK_Expense_Active(target))
            return false
        ; Win+2은 같은 입력칸에서 Win+F2로 이어지므로 Tab을 보내지 않습니다.
        if (leaveField)
        {
            SendInput, {Tab}
            Sleep, 70
        }
        return SSOK_Expense_Active(target)
    }
    finally
    {
        Clipboard := saved
        saved := ""
    }
}
SSOK_Expense_StopForBudget()
{
    global SSOK_ExpenseBusy, SSOK_ExpenseReady, SSOK_ExpenseStage, SSOK_ExpensePendingAdd
    SSOK_ExpenseBusy := false
    SSOK_ExpenseReady := false
    SSOK_ExpenseStage := ""
    SSOK_ExpensePendingAdd := ""
    SSOK_Expense_Log("registration-stopped budget-notice")
}

SSOK_Expense_RemainingRows(before, current, required)
{
    if (before < 0 || current < 0 || current < before || current - before > required)
        return -1
    return required - (current - before)
}

SSOK_Expense_ItemRowSnapshot(target)
{
    global SSOK_ExpenseResolvedRowPath
    ; 기존에 관찰한 Nexacro 품목 표에서 '선택' 2개가 빈 행 1개입니다.
    ; 전체 페이지의 다른 표는 세지 않고 행추가가 속한 품목 영역만 확인합니다.
    tail := "/obj[1]/obj[1]/obj[1]/obj[8]"
    if (SubStr(SSOK_ExpenseResolvedRowPath, 1 - StrLen(tail)) != tail)
        return -1
    root := SSOK_Expense_MSAA_GetEdufineRoot(target, false)
    if (!IsObject(root))
        return -1
    path := SubStr(SSOK_ExpenseResolvedRowPath, 1, StrLen(SSOK_ExpenseResolvedRowPath) - StrLen(tail))
    panel := SSOK_Expense_MSAA_FollowFixedPath(root, path)
    if (!IsObject(panel))
        return -1
    state := {seen:{}, duplicates:0, nodes:0, mask:0, selects:0, stopped:false, deadline:A_TickCount + 3000, target:target}
    SSOK_Expense_ScanItemRows(panel, 0, state)
    if (state.stopped || !SSOK_Expense_MSAA_IsItemHeaderMask(state.mask) || Mod(state.selects, 2))
        return -1
    count := state.selects // 2
    SSOK_Expense_Log("item-row-snapshot rows=" . count)
    return count
}

SSOK_Expense_ScanItemRows(acc, depth, state)
{
    if (state.stopped)
        return
    if (depth > 45 || state.nodes >= 10000 || A_TickCount > state.deadline || !SSOK_Expense_Active(state.target))
    {
        state.stopped := true
        return
    }
    ; 같은 COM 객체가 여러 경로로 노출되어도 한 번만 읽습니다.
    identity := SSOK_Expense_MSAA_Identity({acc:acc, child:0})
    if (identity != "")
    {
        if (state.seen.HasKey(identity))
        {
            state.duplicates++
            return
        }
        state.seen[identity] := acc
    }
    state.nodes++
    status := SSOK_Expense_MSAA_Get(acc, "State", 0)
    if (status != "" && (status & 0x8000))
        return
    name := Trim(SSOK_Expense_MSAA_Get(acc, "Name", 0))
    state.mask |= SSOK_Expense_MSAA_ItemHeaderBit(name)
    if (name = "선택")
        state.selects++
    for _, child in SSOK_Expense_MSAA_GetChildren(acc)
    {
        if (state.stopped)
            return
        if (child.kind = 2)
            SSOK_Expense_ScanItemRows(child.acc, depth + 1, state)
        else
        {
            state.nodes++
            if (state.nodes >= 10000 || A_TickCount > state.deadline || !SSOK_Expense_Active(state.target))
            {
                state.stopped := true
                return
            }
            name := Trim(SSOK_Expense_MSAA_Get(acc, "Name", child.id))
            state.mask |= SSOK_Expense_MSAA_ItemHeaderBit(name)
            if (name = "선택")
                state.selects++
        }
    }
}

; ============================================================
; Win+5 스마트 원인행위 설정 지원
; ------------------------------------------------------------
; 기존 Tab 횟수 방식 대신 K-에듀파인 MSAA 화면을 실제로 읽어 처리합니다.
; - 검수여부      -> 아니오
; - 전자조달구매  -> 자체
; - 총원인행위액을 읽어 개요의 기존 소요예산 금액을 교체
;
; 이 파일 상단의 #2:: 핫키가 아래 함수를 직접 호출합니다.
; Win+5는 외부 연결 없이 이 파일 내부에서 바로 실행됩니다.
; ============================================================

SSOK_Expense_Win2Smart()
{
    global SSOK_ExpenseCancel

    KeyWait, LWin
    KeyWait, RWin
    SendInput, {LWin up}{RWin up}{Alt up}{Ctrl up}{Shift up}
    SSOK_ExpenseCancel := false
    Sleep, 80

    ; 1. 현재 활성화된 K-에듀파인 화면을 MSAA로 읽음
    target := WinExist("A")
    if (!target)
        return false

    root := SSOK_Expense_MSAA_GetEdufineRoot(target, true)
    if !IsObject(root)
    {
        MsgBox, 0x40030, 간편 원인행위 Win+5, K-에듀파인 화면을 읽지 못했습니다.`n원인행위 등록 화면을 맨 앞으로 연 뒤 다시 Win+5를 눌러 주세요.
        return false
    }

    ToolTip, Win+5 화면 확인 중...`n검수여부 / 전자조달구매
    scan := SSOK_Expense_Win2_Scan(root, target)

    if (!IsObject(scan) || scan.stopped)
    {
        ToolTip
        reasonText := scan.reason = "timeout" ? "화면 탐색 시간 초과(30초)" : scan.reason = "inactive-or-cancelled" ? "화면 전환 또는 취소" : scan.reason
        MsgBox, 0x40030, 간편 원인행위 Win+5, % "Win+5 화면 탐색 중단 [개선 v3]`n사유: " . reasonText . "`n읽은 항목: " . scan.nodes . " / 중복 제외: " . scan.duplicates
        return false
    }

    ; 2. 검수여부 -> 아니오
    okInspect := SSOK_Expense_Win2_SetInspectionNo(target, scan.items)
    Sleep, 150

    ; 3. 전자조달구매 -> 자체
    ; 콤보 조작 과정에서 MSAA 트리가 바뀔 수 있으므로 기존 함수 내부 재탐색 사용
    okProcure := SSOK_Expense_Win2_SetProcurementOwn(target, scan.items)
    Sleep, 180

    ; 4. 변경된 화면을 다시 MSAA로 읽고 "총원인행위액" 금액을 찾음
    totalCauseAmount := ""
    root2 := SSOK_Expense_MSAA_GetEdufineRoot(target, true)

    if IsObject(root2)
    {
        scan2 := SSOK_Expense_Win2_Scan(root2, target)

        if (IsObject(scan2) && !scan2.stopped)
            totalCauseAmount := SSOK_Expense_Win2_ReadTotalCauseAmount(scan2.items)
    }

    ; 5. 개요에 사전 입력되어 있는 소요예산 금액을 총원인행위액으로 교체
    okOverviewAmount := false

    if (totalCauseAmount != "")
        okOverviewAmount := SSOK_Expense_Win2_ReplaceOverviewAmount(target, totalCauseAmount)

    ToolTip

    ; 계약설정은 팝업을 열 수 있으므로 개요 갱신 후 마지막에 실행합니다.
    okContract := SSOK_Expense_Win2_OpenContract(target)

    ; 6. 처리 결과를 약 3초 표시
    msg := "Win+5 처리 결과"
    msg .= "`n검수여부 → 아니오: " . (okInspect ? "완료" : "확인 필요")
    msg .= "`n전자조달구매 → 자체: " . (okProcure ? "완료" : "확인 필요")
    msg .= "`n계약설정 클릭: " . (okContract ? "실행" : "확인 필요")

    if (totalCauseAmount = "")
    {
        msg .= "`n총원인행위액 → 금액을 찾지 못함 / 확인 필요"
    }
    else
    {
        msg .= "`n총원인행위액 → " . SSOK_Expense_FormatNumber(totalCauseAmount) . "원"
        msg .= " / 개요 금액 입력: " . (okOverviewAmount ? "완료" : "확인 필요")
    }

    ToolTip, %msg%
    SetTimer, SSOKExpenseClearTip, -3000

    SSOK_Expense_Log("win2-total-cause inspect=" . (okInspect ? 1 : 0)
        . " procure=" . (okProcure ? 1 : 0)
        . " totalCauseFound=" . (totalCauseAmount != "" ? 1 : 0)
        . " overviewAmountSet=" . (okOverviewAmount ? 1 : 0))

    return okInspect || okProcure || okOverviewAmount || okContract
}

; ------------------------------------------------------------
; 화면의 "총원인행위액"을 MSAA에서 찾아 숫자만 반환
; 같은 객체의 Value/Name을 먼저 보고, 없으면 같은 행 오른쪽 값을 찾습니다.
; ------------------------------------------------------------
SSOK_Expense_Win2_ReadTotalCauseAmount(items)
{
    labels := []
    direct := ""
    for _, node in items
    {
        n := SSOK_Expense_Win2_Normalize(node.name)
        if (!RegExMatch(n, "^(총원인행위액|원인행위총액|총원인행위금액|원인행위총금액)(\(원\))?$"))
            continue
        labels.Push(node)
        value := SSOK_Expense_StrictAmount(node.value)
        if (value != "")
        {
            if (direct != "" && direct != value)
                return ""
            direct := value
        }
    }
    if (direct != "")
        return direct
    if (labels.Length() != 1 || !IsObject(labels[1].rect))
        return ""
    label := labels[1].rect
    best := ""
    bestGap := 100000
    for _, node in items
    {
        if (!IsObject(node.rect))
            continue
        r := node.rect
        ; 같은 줄에서 라벨 바로 오른쪽 값만 허용합니다. 날짜/문장 숫자는 제외합니다.
        gap := r.x - (label.x + label.w)
        if (Abs(r.cy - label.cy) > 8 || gap < -2 || gap > 120)
            continue
        value := SSOK_Expense_StrictAmount(node.value)
        if (value = "")
            value := SSOK_Expense_StrictAmount(node.name)
        if (value = "")
            continue
        if (gap < bestGap)
        {
            bestGap := gap
            best := value
        }
        else if (gap = bestGap && best != value)
            return ""
    }
    return best
}

SSOK_Expense_StrictAmount(text)
{
    text := Trim(text, " `t`r`n" . Chr(160))
    if (!RegExMatch(text, "^([0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)\s*원?$", m))
        return ""
    return StrReplace(m1, ",") + 0
}

SSOK_Expense_Win2_ExtractNumericAmount(text)
{
    if (text = "")
        return ""

    ; 1,234,567원 / 1,234,567 / 1234567 모두 허용
    if RegExMatch(text, "([0-9]{1,3}(?:,[0-9]{3})+|[0-9]{4,})\s*원?", m)
        return RegExReplace(m1, "[^0-9]", "")

    ; 소액도 허용하되 0은 제외
    if RegExMatch(text, "(?:^|[^0-9])([1-9][0-9]{0,2})\s*원(?:$|[^0-9])", m)
        return m1 + 0

    return ""
}

; ------------------------------------------------------------
; 개요의 사전입력된 "소요예산" 금액 부분만 총원인행위액으로 교체
; 개요의 나머지 문구는 그대로 유지합니다.
; ------------------------------------------------------------
SSOK_Expense_Win2_ReplaceOverviewAmount(target, amount)
{
    if (amount = "" || amount <= 0 || !WinActive("ahk_id " . target))
        return false

    field := SSOK_Expense_MSAA_ResolveField(target, "overview")
    if !IsObject(field)
        return false

    currentText := SSOK_Expense_MSAA_Get(field.acc, "Value", field.child)

    if (currentText = "")
        currentText := SSOK_Expense_MSAA_Get(field.acc, "Name", field.child)

    if (currentText = "" || !InStr(currentText, "소요예산"))
        return false

    amountNumber := SSOK_Expense_FormatNumber(amount)
    amountKorean := SSOK_Expense_NumberToKorean(amount)
    newAmountText := "금" . amountNumber . "원(금" . amountKorean . "원)"

    ; 기존:
    ;   나. 소요예산: 금935,000원(금구십삼만오천원)
    ; 금액 부분만 교체하고 앞뒤 문구는 그대로 둡니다.
    pattern := "(소요예산\s*:\s*)금?\s*[0-9][0-9,]*\s*원(?:\s*\(금[^)\r\n]*원\))?"
    replacement := "$1" . newAmountText
    changedText := RegExReplace(currentText, pattern, replacement, replacedCount, 1)

    ; 화면 문구가 조금 다른 경우: 소요예산: 뒤의 한 줄만 교체
    if (replacedCount = 0)
    {
        pattern2 := "(소요예산\s*:\s*)[^\r\n]*"
        changedText := RegExReplace(currentText, pattern2, "$1" . newAmountText, replacedCount, 1)
    }

    if (replacedCount = 0 || changedText = currentText)
        return false

    if (!SSOK_Expense_MSAA_FocusField(field, target))
        return false

    saved := ClipboardAll

    try
    {
        Clipboard := ""
        Clipboard := changedText
        ClipWait, 0.5

        if (ErrorLevel || !WinActive("ahk_id " . target))
            return false

        SendInput, ^a
        Sleep, 25
        SendInput, ^v
        Sleep, 130
        SendInput, {Tab}
        Sleep, 100

        if (!WinActive("ahk_id " . target))
            return false

        ; 가능한 경우 실제 반영값까지 확인
        verify := SSOK_Expense_MSAA_Get(field.acc, "Value", field.child)

        if (verify = "")
            return true

        return InStr(verify, amountNumber) || InStr(RegExReplace(verify, "[^0-9]", ""), amount . "")
    }
    finally
    {
        Clipboard := saved
        saved := ""
    }
}


SSOK_Expense_Win2_OpenContract(target)
{
    if (!SSOK_Expense_Active(target))
        return false
    root := SSOK_Expense_MSAA_GetEdufineRoot(target, true)
    if (!IsObject(root))
        return false
    scan := SSOK_Expense_Win2_Scan(root, target)
    if (scan.stopped)
        return false
    hits := SSOK_Expense_Win2_FindExact(scan.items, ["계약설정"], "43")
    if (hits.Length() != 1)
        return false
    ; 포커스만 옮기는 동작을 클릭 성공으로 처리하지 않습니다.
    try
    {
        hits[1].acc.accDoDefaultAction(hits[1].child)
        SSOK_Expense_Log("win2-contract-action")
        return true
    }
    catch
        return false
}
SSOK_Expense_Win2_Scan(root, target, overviewOnly := false)
{
    state := {overviewOnly:overviewOnly, items:[], seen:{}, duplicates:0, nodes:0, limit:40000, deadline:A_TickCount + 30000, target:target, stopped:false}
    started := A_TickCount
    SSOK_Expense_Win2_Walk(root, 0, state)
    SSOK_Expense_Log("win2-scan-v3 duplicates=" . state.duplicates . " nodes=" . state.nodes . " items=" . state.items.Length() . " stopped=" . state.stopped . " reason=" . state.reason . " elapsedMs=" . (A_TickCount - started))
    return state
}

SSOK_Expense_Win2_Walk(acc, depth, state)
{
    if (state.stopped)
        return
    if (depth > 160 || state.nodes >= state.limit || A_TickCount > state.deadline
        || !SSOK_Expense_Active(state.target))
    {
        state.reason := depth > 160 ? "depth" : state.nodes >= state.limit ? "node-limit" : A_TickCount > state.deadline ? "timeout" : "inactive-or-cancelled"
        state.stopped := true
        return
    }

    ; 같은 COM 객체가 여러 경로로 노출되어도 한 번만 읽습니다.
    identity := SSOK_Expense_MSAA_Identity({acc:acc, child:0})
    if (identity != "")
    {
        if (state.seen.HasKey(identity))
        {
            state.duplicates++
            return
        }
        state.seen[identity] := acc
    }
    state.nodes++
    status := SSOK_Expense_MSAA_Get(acc, "State", 0)
    ; 루트 아래 숨김/화면 밖 분기는 현재 표시된 항목 탐색에서 제외합니다.
    if (status != "" && ((status & 0x8000) || (depth > 0 && (status & 0x10000))))
        return

    SSOK_Expense_Win2_Record(acc, 0, state, status)
    children := SSOK_Expense_MSAA_GetChildren(acc)
    if !IsObject(children)
        return

    for _, item in children
    {
        if (state.stopped)
            return

        if (item.kind = 2)
            SSOK_Expense_Win2_Walk(item.acc, depth + 1, state)
        else
        {
            state.nodes++
            if (state.nodes >= state.limit || A_TickCount > state.deadline
                || !SSOK_Expense_Active(state.target))
            {
                state.reason := state.nodes >= state.limit ? "node-limit" : A_TickCount > state.deadline ? "timeout" : "inactive-or-cancelled"
                state.stopped := true
                return
            }
            SSOK_Expense_Win2_Record(acc, item.id, state)
        }
    }
}

SSOK_Expense_Win2_Record(acc, child, state, status := "")
{
    role := SSOK_Expense_MSAA_Get(acc, "Role", child)
    ; 구조용 컨테이너의 이름/값/좌표는 입력 항목 매칭에 사용하지 않습니다.
    if (InStr(",9,10,15,16,18,20,24,25,26,", "," . role . ","))
        return
    name := Trim(SSOK_Expense_MSAA_Get(acc, "Name", child))
    value := Trim(SSOK_Expense_MSAA_Get(acc, "Value", child))
    if (status = "")
        status := SSOK_Expense_MSAA_Get(acc, "State", child)
    if (status != "" && (status & 0x8000))
        return

    ; 텍스트가 없는 입력/콤보/라디오도 라벨 근접 탐색에 필요합니다.
    if (name = "" && value = "" && role != 42 && role != 43 && role != 44 && role != 45 && role != 46)
        return

    ; Win+2은 총액/개요 후보에만 좌표를 요청합니다.
    ; 전체 컨트롤의 accLocation 호출을 피하되 탐색 자체는 끝까지 수행합니다.
    if (state.overviewOnly)
    {
        n := SSOK_Expense_Win2_Normalize(name)
        relevant := RegExMatch(n, "^(총원인행위액|원인행위총액|총원인행위금액|원인행위총금액)(\(원\))?$")
            || (role = 42 && RegExMatch(value, SSOK_Expense_Win3AmountPattern()))
            || SSOK_Expense_StrictAmount(value) != "" || SSOK_Expense_StrictAmount(name) != ""
        if (!relevant)
            return
    }
    rect := SSOK_Expense_Win2_GetRect(acc, child)
    state.items.Push({acc:acc, child:child, name:name, value:value, role:role, state:status, rect:rect})
}

SSOK_Expense_Win2_GetRect(acc, child)
{
    try
    {
        VarSetCapacity(x, 4, 0), VarSetCapacity(y, 4, 0)
        VarSetCapacity(w, 4, 0), VarSetCapacity(h, 4, 0)
        acc.accLocation(ComObj(0x4003, &x), ComObj(0x4003, &y)
            , ComObj(0x4003, &w), ComObj(0x4003, &h), child)
        x := NumGet(x, 0, "Int"), y := NumGet(y, 0, "Int")
        w := NumGet(w, 0, "Int"), h := NumGet(h, 0, "Int")
        if (w > 0 && h > 0)
            return {x:x, y:y, w:w, h:h, cx:x + w/2, cy:y + h/2}
    }
    return ""
}

SSOK_Expense_Win2_Normalize(text)
{
    text := Trim(text)
    text := RegExReplace(text, "[\s\x{00A0}:：*·]", "")
    return text
}

SSOK_Expense_Win2_FindExact(items, names, roles := "")
{
    out := []
    for _, node in items
    {
        n := SSOK_Expense_Win2_Normalize(node.name)
        v := SSOK_Expense_Win2_Normalize(node.value)
        matched := false
        for _, wanted in names
        {
            wantedN := SSOK_Expense_Win2_Normalize(wanted)
            if (n = wantedN || v = wantedN)
            {
                matched := true
                break
            }
        }
        if (!matched)
            continue
        if (roles != "" && !InStr("," . roles . ",", "," . node.role . ","))
            continue
        out.Push(node)
    }
    return out
}

SSOK_Expense_Win2_FindLabel(items, names)
{
    hits := SSOK_Expense_Win2_FindExact(items, names)
    if (!hits.Length())
        return ""

    ; 화면에 실제 위치가 있는 텍스트 라벨을 우선합니다.
    for _, node in hits
    {
        if (IsObject(node.rect) && node.role = 42)
            return node
    }
    for _, node in hits
    {
        if IsObject(node.rect)
            return node
    }
    return hits[1]
}

SSOK_Expense_Win2_FindNear(items, anchor, roles, exactNames := "", maxY := 95)
{
    if (!IsObject(anchor) || !IsObject(anchor.rect))
        return ""

    best := ""
    bestScore := 2147483647
    for _, node in items
    {
        if (!IsObject(node.rect))
            continue
        if (roles != "" && !InStr("," . roles . ",", "," . node.role . ","))
            continue

        if IsObject(exactNames)
        {
            n := SSOK_Expense_Win2_Normalize(node.name)
            v := SSOK_Expense_Win2_Normalize(node.value)
            nameOk := false
            for _, wanted in exactNames
            {
                wantedN := SSOK_Expense_Win2_Normalize(wanted)
                if (n = wantedN || v = wantedN)
                {
                    nameOk := true
                    break
                }
            }
            if (!nameOk)
                continue
        }

        dy := Abs(node.rect.cy - anchor.rect.cy)
        if (dy > maxY)
            continue

        ; 같은 행에서 라벨 오른쪽의 컨트롤을 가장 우선합니다.
        dx := node.rect.cx - anchor.rect.cx
        if (dx < -60)
            continue
        score := dy * 12 + Abs(dx - 150)
        if (score < bestScore)
        {
            bestScore := score
            best := node
        }
    }
    return best
}

SSOK_Expense_Win2_ActivateNode(node, target)
{
    if (!IsObject(node) || !WinActive("ahk_id " . target))
        return false

    try
    {
        node.acc.accDoDefaultAction(node.child)
        Sleep, 120
        return WinActive("ahk_id " . target)
    }
    catch
    {
    }

    try
    {
        ; TAKEFOCUS(1) + TAKESELECTION(2)
        node.acc.accSelect(3, node.child)
        Sleep, 100
        return WinActive("ahk_id " . target)
    }
    catch
    {
        return false
    }
}

SSOK_Expense_Win2_SetInspectionNo(target, items)
{
    label := SSOK_Expense_Win2_FindLabel(items, ["검수여부", "검수 여부"])
    noNode := ""

    if IsObject(label)
        noNode := SSOK_Expense_Win2_FindNear(items, label, "45,44,43,42", ["아니오", "아니요"], 80)

    if !IsObject(noNode)
    {
        hits := SSOK_Expense_Win2_FindExact(items, ["아니오", "아니요"], "45,44,43")
        if (hits.Length() = 1)
            noNode := hits[1]
    }

    if !IsObject(noNode)
        return false

    ; MSAA checked 상태(0x10)이면 이미 아니오가 선택된 상태입니다.
    if (noNode.state != "" && (noNode.state & 0x10))
        return true

    return SSOK_Expense_Win2_ActivateNode(noNode, target)
}

SSOK_Expense_Win2_SelectOwnKeys(target)
{
    if (!SSOK_Expense_Active(target))
        return false
    SendInput, !{Down}
    Sleep, 150
    if (!SSOK_Expense_Active(target))
        return false
    SendInput, {Home}
    Sleep, 80
    Loop, 4
    {
        if (!SSOK_Expense_Active(target))
            return false
        SendInput, {Down}
        Sleep, 80
    }
    if (!SSOK_Expense_Active(target))
        return false
    SendInput, {Enter}
    Sleep, 180
    return SSOK_Expense_Active(target)
}
SSOK_Expense_Win2_SetProcurementOwn(target, items)
{
    labelNames := ["전자조달구매", "전자도달구매"]
    label := SSOK_Expense_Win2_FindLabel(items, labelNames)
    combo := ""

    ; 라벨 자체가 ComboBox로 노출되는 경우
    hits := SSOK_Expense_Win2_FindExact(items, labelNames, "46")
    if (hits.Length())
        combo := hits[1]

    ; 라벨과 별도의 ComboBox인 경우
    if (!IsObject(combo) && IsObject(label))
        combo := SSOK_Expense_Win2_FindNear(items, label, "46", "", 90)

    ; 일부 Nexacro 화면은 ComboBox를 editable text(role 42)로 노출합니다.
    if (!IsObject(combo) && IsObject(label))
    {
        candidate := SSOK_Expense_Win2_FindNear(items, label, "42", "", 90)
        if (IsObject(candidate) && SSOK_Expense_Win2_Normalize(candidate.name) != SSOK_Expense_Win2_Normalize(label.name))
            combo := candidate
    }

    if !IsObject(combo)
        return false

    if (SSOK_Expense_Win2_Normalize(combo.value) = "자체"
        || SSOK_Expense_Win2_Normalize(combo.name) = "자체")
        return true

    ; 목록: 선택 / G2B(중앙조달) / S2B / eaT / 자체 / G2B(자체조달)
    ; 기본동작이 포커스만 옮기는 Nexacro 콤보도 명시적으로 펼칩니다.
    if (!SSOK_Expense_MSAA_FocusField(combo, target))
    {
        SSOK_Expense_Log("win2-procurement-focus-failed")
        return false
    }
    if (!SSOK_Expense_Win2_SelectOwnKeys(target))
        return false
    ; 키 전송 성공만으로 완료로 보고하지 않습니다.
    Loop, 4
    {
        if (!SSOK_Expense_Active(target))
            return false
        current := SSOK_Expense_MSAA_Get(combo.acc, "Value", combo.child)
        if (SSOK_Expense_Win2_Normalize(current) = "자체")
        {
            SSOK_Expense_Log("win2-procurement-own-verified")
            return true
        }
        Sleep, 150
    }
    SSOK_Expense_Log("win2-procurement-selection-not-verified")
    return false
}

SSOK_Expense_Win2_ReadOverviewAmount(target, items := "")
{
    ; Win+1에서 이미 검증한 개요 필드 탐색 로직을 우선 재사용합니다.
    field := SSOK_Expense_MSAA_ResolveField(target, "overview")
    if IsObject(field)
    {
        text := SSOK_Expense_MSAA_Get(field.acc, "Value", field.child)
        if (text = "")
            text := SSOK_Expense_MSAA_Get(field.acc, "Name", field.child)
        amount := SSOK_Expense_Win2_ExtractAmount(text)
        if (amount != "")
            return amount
    }

    ; 개요 필드 이름이 세션에 따라 다르게 노출되는 경우 전체 표시 텍스트에서 보조 탐색합니다.
    if IsObject(items)
    {
        for _, node in items
        {
            text := node.value != "" ? node.value : node.name
            if (!InStr(text, "소요예산") && !InStr(text, "금액"))
                continue
            amount := SSOK_Expense_Win2_ExtractAmount(text)
            if (amount != "")
                return amount
        }
    }
    return ""
}

SSOK_Expense_Win2_ExtractAmount(text)
{
    if (text = "")
        return ""

    if RegExMatch(text, "소요예산\s*[:：]?\s*금?\s*([0-9][0-9,]*)\s*원", m)
        return RegExReplace(m1, "[^0-9]", "")

    if RegExMatch(text, "금액\s*[:：]?\s*금?\s*([0-9][0-9,]*)\s*원", m)
        return RegExReplace(m1, "[^0-9]", "")

    ; 개요 안에 금액 표기가 하나뿐인 경우를 위한 최종 보조 패턴
    if RegExMatch(text, "금\s*([0-9][0-9,]*)\s*원", m)
        return RegExReplace(m1, "[^0-9]", "")

    return ""
}

SSOK_Expense_Win2_SetCauseAmount(target, items, amount)
{
    label := SSOK_Expense_Win2_FindLabel(items, ["원인행위액", "원인 행위액"])
    field := ""

    ; 원인행위액이라는 이름 자체를 가진 편집 컨트롤을 먼저 찾습니다.
    for _, node in items
    {
        n := SSOK_Expense_Win2_Normalize(node.name)
        if (!RegExMatch(n, "^원인행위액(입력)?$") || node.role != 42)
            continue
        if (SSOK_Expense_MSAA_Usable(node.acc, node.child, true))
        {
            field := node
            break
        }
    }

    ; 라벨 오른쪽의 편집 가능한 입력칸을 찾습니다.
    if (!IsObject(field) && IsObject(label))
    {
        near := SSOK_Expense_Win2_FindNear(items, label, "42", "", 80)
        if (IsObject(near) && SSOK_Expense_MSAA_Usable(near.acc, near.child, true))
            field := near
    }

    if !IsObject(field)
        return false
    if (!SSOK_Expense_MSAA_FocusField(field, target))
        return false

    saved := ClipboardAll
    try
    {
        Clipboard := ""
        Clipboard := amount
        ClipWait, 0.5
        if (ErrorLevel || !WinActive("ahk_id " . target))
            return false
        SendInput, ^a
        Sleep, 30
        SendInput, ^v
        Sleep, 130
        SendInput, {Tab}
        Sleep, 100
        return WinActive("ahk_id " . target)
    }
    finally
    {
        Clipboard := saved
        saved := ""
    }
}

; =========================================================
; Win + 1 / Win + 3 K-에듀파인 보조 실행 루틴
; - 기존 ssok_tool.ahk에 있던 기능을 그대로 이동
; - Win+1 / Win+5 / Win+2 관련 기능을 expense 모듈에서 일괄 관리
; =========================================================
; =========================================================
; Win + 4 : K-에듀파인 사용자 지정 Tab 순서 실행
; ---------------------------------------------------------
; 순서: Tab 12 → Left 1 → Tab 7 → Space → Tab 1 → Space → Tab 16 → Down 1 → 3초 대기 → Shift+Tab 42 → Enter → Enter
; =========================================================
#If SSOK_Expense_HotkeyContext()

#If

SSOK_Expense_HotkeyContext()
{
    return true
}


; =========================================================
; =========================================================
; 원인행위유형선택 확인 후 Win+5 뒷부분 자동 실행
; ---------------------------------------------------------
; 현재 비활성화: SSOK_EnableCauseTypeAutoAfter := 1 로 켜기 전까지 실행되지 않습니다.
; UIA/마우스 위치 판독은 사용하지 않습니다.
; 별도 선택창 제목이 잡히는 경우에만, 선택 후 창이 닫히면 Space 없이 Tab 10부터 실행
; =========================================================
; 원인행위유형선택 후 Enter/LButton 자동감시는 현재 비활성화 상태이므로
; 다른 모듈의 동일 핫키와 충돌하지 않도록 핫키 등록은 하지 않습니다.
SSOK_Expense_Win1_AutoAfterTypeConfirm_Start:
    if (SSOK_Expense_Win1_AutoAfterTypeConfirmPending)
        return
    WinGet, SSOK_Expense_Win1_AutoCauseHwnd, ID, A
    if (SSOK_Expense_Win1_AutoCauseHwnd = "")
        return
    SSOK_Expense_Win1_AutoAfterTypeConfirmPending := 1
    SetTimer, SSOK_Expense_Win1_AutoAfterTypeConfirm_Run, -80
return

SSOK_Expense_Win1_AutoAfterTypeConfirm_Run:
    WinWaitClose, ahk_id %SSOK_Expense_Win1_AutoCauseHwnd%,, 5
    if (ErrorLevel)
    {
        SSOK_Expense_Win1_AutoAfterTypeConfirmPending := 0
        return
    }
    Sleep, 900
    Gosub, SSOK_Expense_DoWin1_KEdufine_TabSeq_AfterTypeConfirm
    SSOK_Expense_Win1_AutoAfterTypeConfirmPending := 0
return

SSOK_Expense_DoWin4_KEdufine_TabSeq:
    KeyWait, LWin
    KeyWait, RWin
    SendInput, {LWin up}{RWin up}{Alt up}{Ctrl up}{Shift up}
    SetKeyDelay, 80, 40
    Sleep, 150

    SendInput, {Tab 12}
    Sleep, 180
    SendInput, {Left}
    Sleep, 180
    SendInput, {Tab 7}
    Sleep, 180
    SendInput, {Space}
    Sleep, 180
    SendInput, {Tab}
    Sleep, 180
    SendInput, {Space}
    Sleep, 180
    SendInput, {Tab 16}
    Sleep, 180
    SendInput, {Down}
    Sleep, 3000
    SendInput, +{Tab 42}
    Sleep, 180
    SendInput, {Enter}
    Sleep, 180
    SendInput, {Enter}
return

SSOK_Expense_DoWin1_KEdufine_TabSeq_10_1_4:
    KeyWait, LWin
    KeyWait, RWin
    SendInput, {LWin up}{RWin up}{Alt up}{Ctrl up}{Shift up}
    SetKeyDelay, 80, 40
    Sleep, 150

    ToolTip, Win+1 K-에듀파인 사용자 지정 Tab 순서 실행 중...
    SetTimer, SSOK_Expense_Win1_TabSeq_ClearTip, -2500

    ; 요청 순서 그대로 실행
    ; Tab 10번 → ↓ 1번 → Tab 1번 → ↓ 4번 → Tab 2번 → Enter → 11 → Enter
    SendInput, {Space}
    Sleep, 1000
    SendInput, {Tab 10}
    Sleep, 180
    SendInput, {Down}
    Sleep, 180
    SendInput, {Tab}
    Sleep, 180
    SendInput, {Down 4}
    Sleep, 180
    SendInput, {Tab 2}
    Sleep, 180
    SendInput, {Enter}
    Sleep, 180
    SendInput, 11
    Sleep, 120
    SendInput, {Enter}
    Sleep, 300
    SendInput, {Tab 7}
    Sleep, 180
    SendInput, {Down}
    Sleep, 120
    SendInput, {WheelDown 1}
return

SSOK_Expense_DoWin1_KEdufine_TabSeq_AfterTypeConfirm:
    SetKeyDelay, 80, 40
    Sleep, 150
    SendInput, {Tab 10}
    Sleep, 120
    SendInput, {Down 1}
    Sleep, 120
    SendInput, {Tab 1}
    Sleep, 120
    SendInput, {Down 4}
    Sleep, 120
    SendInput, {Tab 2}
    Sleep, 120
    SendInput, {Enter}
    Sleep, 900
    SendInput, 11
    Sleep, 300
    SendInput, {Enter}
    Sleep, 300
    SendInput, {Tab 7}
    Sleep, 180
    SendInput, {Down}
    Sleep, 120
    SendInput, {WheelDown 1}
return

SSOK_Expense_IsCauseTypeWindowActive()
{
    WinGetTitle, SSOK_CauseTypeTitle, A
    return InStr(SSOK_CauseTypeTitle, "원인행위유형선택")
}

SSOK_Expense_Win1_TabSeq_ClearTip:
    ToolTip
return


SSOK_Expense_Win3AmountPattern()
{
    ; 개요 탐색과 금액 교체가 같은 문구 목록을 사용합니다.
    ; 단가/개당 금액은 대상에 포함하지 않습니다.
    labels := "총[ `t]*소요[ `t]*예산[ `t]*액|총[ `t]*소요[ `t]*예산[ `t]*금액|총[ `t]*소요[ `t]*예산|소요[ `t]*예산[ `t]*총액|소요[ `t]*예산[ `t]*금액|소요[ `t]*예산[ `t]*액|소요[ `t]*예산|예산[ `t]*총액|총[ `t]*예산[ `t]*금액|총[ `t]*예산[ `t]*액|총[ `t]*예산|예산[ `t]*금액|예산[ `t]*액|예산|총[ `t]*지출[ `t]*금액|지출[ `t]*총액|지출[ `t]*금액|지출[ `t]*액|총[ `t]*집행[ `t]*금액|집행[ `t]*총액|집행[ `t]*금액|집행[ `t]*액|총[ `t]*구매[ `t]*금액|총[ `t]*구매[ `t]*액|구매[ `t]*총액|구매[ `t]*금액|구매[ `t]*액|총[ `t]*구입[ `t]*금액|총[ `t]*구입[ `t]*액|구입[ `t]*예산|구입[ `t]*총액|구입[ `t]*금액|구입[ `t]*액|총[ `t]*지급[ `t]*금액|총[ `t]*지급[ `t]*액|지급[ `t]*총액|지급[ `t]*금액|지급[ `t]*액|총[ `t]*계약[ `t]*금액|계약[ `t]*총액|계약[ `t]*금액|계약[ `t]*액|원인행위[ `t]*총액|원인행위[ `t]*금액|원인행위[ `t]*액|총[ `t]*사용[ `t]*금액|사용[ `t]*총액|사용[ `t]*금액|사용[ `t]*액|총[ `t]*결제[ `t]*금액|결제[ `t]*총액|결제[ `t]*금액|결제[ `t]*액|총[ `t]*청구[ `t]*금액|청구[ `t]*총액|청구[ `t]*금액|청구[ `t]*액|합계[ `t]*금액|합계[ `t]*액|합계|총[ `t]*금액|총액|소요[ `t]*금액|소요[ `t]*액|강사비|강사료|여비|금[ `t]*액"

    ; 기존 숫자 뒤에 붙은 한글 금액은 모두 지웁니다.
    ; 예: 금207,000원(금이십만칠천원)(이십만칠천원정) -> 금151,560원
    ; 이후 Win+F2가 선택된 개요 전체를 다시 정리하면서 새 숫자 기준 한글금액을 작성합니다.
    oldKoreanAmount := "(?:금[ `t]*[영일이삼사오육칠팔구십백천만억조경0-9, `t]+[ `t]*원(?:정)?|[영일이삼사오육칠팔구십백천만억조경0-9, `t]+[ `t]*원(?:정)?)"
    return "(?<![가-힣A-Za-z0-9])(?<!개당[ `t])(?<!단위당[ `t])((?:" . labels . ")[ `t]*[:：]?[ `t]*)금?[ `t]*[0-9][0-9,]*[ `t]*원?(?:[ `t]*\(" . oldKoreanAmount . "\))*"

}

SSOK_Expense_Win3AmountText(text, amount)
{
    ; 숫자 금액을 교체하고 한글 금액은 마지막 Win+F2에서 작성합니다.
    replacement := "금" . SSOK_Expense_FormatNumber(amount) . "원"
    pattern := SSOK_Expense_Win3AmountPattern()

    pos := RegExMatch(text, pattern, m)
    if (!pos)
        return ""

    return SubStr(text, 1, pos - 1) . m1 . replacement . SubStr(text, pos + StrLen(m))
}

SSOK_Expense_Win3Overview()
{
    global SSOK_ExpenseBusy, SSOK_ExpenseCancel
    if (SSOK_ExpenseBusy)
        return false
    target := WinExist("A")
    SSOK_ExpenseCancel := false
    SSOK_ExpenseBusy := true
    try
    {
        SSOK_Expense_Win3Progress(target)

        ; 매번 현재 화면에서 라벨과 금액을 함께 찾습니다. INI 좌표는 사용하지 않습니다.
        amount := SSOK_Expense_Win3_TryReadTotal(target, false)

        ; 빠른 탐색에서 읽지 못하면 기존 전체 화면 탐색으로 재확인합니다.
        if (amount = "")
        {
            root := SSOK_Expense_MSAA_GetEdufineRoot(target, true)
            if (!IsObject(root))
                throw Exception("K-에듀파인 화면을 찾지 못했습니다.")
            scan := SSOK_Expense_Win2_Scan(root, target, true)
            if (scan.stopped)
                throw Exception("화면 탐색이 중단되었습니다. 원인행위총액이 보이게 한 뒤 다시 실행해 주세요.")
            amount := SSOK_Expense_Win2_ReadTotalCauseAmount(scan.items)
            if (amount != "")
                SSOK_Expense_Win3_RememberTotal(scan.items, target)
        }

        if (amount = "")
            throw Exception("원인행위총액을 찾지 못했습니다.")

        ; 개요 입력란은 찾지 않습니다. 사용자가 현재 커서를 둔 입력칸을 그대로 사용합니다.
        if (!SSOK_Expense_Active(target))
            return false

        saved := ClipboardAll
        try
        {
            Clipboard := ""
            SendInput, ^a
            Sleep, 40
            SendInput, ^c
            ClipWait, 0.5
            if (ErrorLevel)
                throw Exception("현재 입력란의 내용을 읽지 못했습니다.")
            current := Clipboard

            if (Trim(current) = "")
                throw Exception("현재 입력란이 비어 있어 정리할 내용이 없습니다.")
            if (DOC_FindTableStartLine(current) > 0)
                throw Exception("현재 입력란에 표가 있어 자동 정리를 중단했습니다.")

            changed := SSOK_Expense_Win3AmountText(current, amount)
            if (changed = "")
                throw Exception("현재 입력란에서 총액·금액·구매액·지급액 등 총금액 항목을 찾지 못했습니다. 기존 내용은 유지됩니다.")

            Clipboard := ""
            Clipboard := changed
            ClipWait, 0.5
            if (ErrorLevel || !SSOK_Expense_Active(target))
                throw Exception("금액을 입력할 준비를 하지 못했습니다.")

            SendInput, ^a
            Sleep, 30
            SendInput, ^v
            Sleep, 120
        }
        finally
        {
            Clipboard := saved
            saved := ""
        }

        ; 순서 고정:
        ; 1) 숫자 총금액 교체  2) 기존 한글금액 삭제  3) 개요 전체 선택  4) 마지막에 기존 Win+F2 실행
        if (!SSOK_Expense_Active(target))
            return false
        SendInput, ^a
        Sleep, 120
        SSOK_Expense_Win3Progress(0)

        ; Win+2 함수 내부에서 바로 SSOK_DoF2를 호출하지 않습니다.
        ; 함수가 완전히 종료된 뒤 별도 타이머에서 현재 개요를 다시 전체 선택하고
        ; 기존 Win+F2 루틴(SSOK_DoF2)을 실행합니다.
        SetTimer, SSOK_Expense_Win3_RunFinalF2, -180
        return true
    }
    catch error
    {
        SSOK_Expense_Win3Progress(0)
        SSOK_Expense_Log("win3-error message=" . error.Message . " what=" . error.What . " line=" . error.Line . " extra=" . error.Extra)
        MsgBox, 48, 간편 원인행위 Win+2, % "원인행위총액 자동 읽기 또는 개요 정리를 완료하지 못했습니다.`n개요 입력칸과 원인행위총액이 보이는지 확인해 주세요.`n`n오류: " . error.Message . "`n위치: " . error.What . " (" . error.Line . ")"
        return false
    }
    finally
    {
        SSOK_Expense_Win3Progress(0)
        SSOK_ExpenseBusy := false
    }
}

; ------------------------------------------------------------
; Win+2 마지막 Win+F2 실행
; - Win+2 함수가 완전히 끝난 뒤 별도 스레드에서 실행
; - 현재 개요 입력칸을 다시 전체 선택한 후 기존 SSOK_DoF2를 그대로 호출
; ------------------------------------------------------------
SSOK_Expense_Win3_RunFinalF2:
    SendInput, {End}
    Sleep, 120
    Gosub, SSOK_DoF2
return


; ------------------------------------------------------------
; Win+2 원인행위총액 위치 캐시
; - 한 번 찾은 라벨 위치를 창 기준 상대좌표로 저장합니다.
; - 다음 실행부터는 트리 탐색 없이 해당 위치만 직접 확인합니다.
; - 화면 배치가 달라져 읽기에 실패하면 기존 Fast 탐색으로 자동 재학습합니다.
; ------------------------------------------------------------
SSOK_Expense_Win3_TryReadTotal(target, cached)
{
    ; 저장 위치가 없거나 조회 중 오류가 나면 다음 탐색 단계로 넘어갑니다.
    try
    {
        if (cached)
            return SSOK_Expense_Win3_ReadTotalCauseCached(target)
        return SSOK_Expense_Win3_FindTotalCauseFast(target)
    }
    catch error
    {
        SSOK_Expense_Log("win3-read-retry cached=" . cached . " message=" . error.Message . " line=" . error.Line)
        return ""
    }
}
SSOK_Expense_Win3_ReadTotalCauseCached(target)
{
    if (!SSOK_Expense_Active(target))
        return ""

    file := SSOK_Expense_PathCacheFile()
    IniRead, rx, %file%, ExpenseMSAA, TotalLabelX, ERROR
    IniRead, ry, %file%, ExpenseMSAA, TotalLabelY, ERROR
    IniRead, rw, %file%, ExpenseMSAA, TotalLabelW, ERROR
    IniRead, rh, %file%, ExpenseMSAA, TotalLabelH, ERROR

    if (rx = "ERROR" || ry = "ERROR" || rw = "ERROR" || rh = "ERROR")
        return ""

    ; 손상된 좌표는 실제 화면 조회에 사용하지 않습니다.
    for _, value in [rx, ry, rw, rh]
    {
        if (!RegExMatch(value, "^-?\d+$"))
            return ""
    }
    if (rw <= 0 || rh <= 0)
        return ""
    WinGetPos, wx, wy,,, ahk_id %target%
    if (wx = "" || wy = "")
        return ""

    rect := {x:wx + rx + 0, y:wy + ry + 0, w:rw + 0, h:rh + 0}
    rect.cx := rect.x + rect.w/2
    rect.cy := rect.y + rect.h/2

    ; 라벨 객체 자체에 금액이 같이 노출되는 환경을 먼저 1회 점 조회합니다.
    hit := SSOK_Expense_Win3ProgressPoint(Round(rect.cx), Round(rect.cy))
    if (!SSOK_Expense_Win3_IsTotalLabel(hit))
        return ""
    if (IsObject(hit))
    {
        amount := SSOK_Expense_StrictAmount(SSOK_Expense_MSAA_Get(hit.acc, "Value", hit.child))
        if (amount = "")
            amount := SSOK_Expense_StrictAmount(SSOK_Expense_MSAA_Get(hit.acc, "Name", hit.child))
        if (amount != "")
            return amount
    }

    ; 일반 Nexacro 화면은 저장된 라벨 바로 오른쪽의 금액만 확인합니다.
    return SSOK_Expense_Win3_AmountRightOfLabel(rect, target)
}

SSOK_Expense_Win3_SaveTotalCauseCache(rect, target)
{
    if (!IsObject(rect) || !SSOK_Expense_Active(target))
        return false

    WinGetPos, wx, wy,,, ahk_id %target%
    if (wx = "" || wy = "")
        return false

    rx := Round(rect.x - wx)
    ry := Round(rect.y - wy)
    rw := Round(rect.w)
    rh := Round(rect.h)

    file := SSOK_Expense_PathCacheFile()
    IniWrite, %rx%, %file%, ExpenseMSAA, TotalLabelX
    IniWrite, %ry%, %file%, ExpenseMSAA, TotalLabelY
    IniWrite, %rw%, %file%, ExpenseMSAA, TotalLabelW
    IniWrite, %rh%, %file%, ExpenseMSAA, TotalLabelH
    return true
}

; ------------------------------------------------------------
; Win+2 전용 원인행위총액 빠른 탐색
; - 기존 Win+5 전체 스캔 함수는 수정/삭제하지 않습니다.
; - Name/Value만 최소 조회하고 라벨 발견 즉시 중단합니다.
; - 라벨 오른쪽 120px 범위를 AccessibleObjectFromPoint로 확인합니다.
; - 실패하면 호출부에서 기존 전체 MSAA 스캔으로 자동 fallback 합니다.
; ------------------------------------------------------------
SSOK_Expense_Win3_FindTotalCauseFast(target)
{
    if (!SSOK_Expense_Active(target))
        return ""

    started := A_TickCount
    root := SSOK_Expense_MSAA_GetEdufineRoot(target, false)
    if (!IsObject(root))
        root := SSOK_Expense_MSAA_GetEdufineRoot(target, true)
    if (!IsObject(root))
        return ""

    ; 빠른 검색도 기존 전체 검색과 동일하게 중복 객체를 제거하고 숨김/화면 밖 가지를 건너뜁니다.
    ; 불필요한 반복 탐색을 크게 줄이되, 느린 PC에서도 너무 일찍 종료되지 않도록 최대 6초만 허용합니다.
    state := {target:target, nodes:0, limit:30000, deadline:A_TickCount + 6000
        , found:"", stopped:false, seen:{}, duplicates:0}
    SSOK_Expense_Win3_WalkTotalFast(root, 0, state)

    if (!IsObject(state.found))
    {
        SSOK_Expense_Log("win3-fast-total miss nodes=" . state.nodes . " duplicates=" . state.duplicates . " elapsedMs=" . (A_TickCount - started))
        return ""
    }

    ; 후보를 찾는 단계에서 실제 금액까지 확인한 결과만 사용합니다.
    SSOK_Expense_Log("win3-fast-total live nodes=" . state.nodes . " duplicates=" . state.duplicates . " elapsedMs=" . (A_TickCount - started))
    return state.found.amount
}

SSOK_Expense_Win3_WalkTotalFast(acc, depth, state)
{
    if (state.stopped || IsObject(state.found))
        return

    if (depth > 160 || state.nodes >= state.limit || A_TickCount > state.deadline
        || !SSOK_Expense_Active(state.target))
    {
        state.stopped := true
        return
    }

    ; 같은 COM/MSAA 객체가 여러 경로로 반복 노출되는 경우 한 번만 탐색합니다.
    identity := SSOK_Expense_MSAA_Identity({acc:acc, child:0})
    if (identity != "")
    {
        if (state.seen.HasKey(identity))
        {
            state.duplicates++
            return
        }
        state.seen[identity] := acc
    }

    ; 숨김 또는 화면 밖의 큰 가지는 내려가지 않습니다.
    status := SSOK_Expense_MSAA_Get(acc, "State", 0)
    if (status != "" && ((status & 0x8000) || (depth > 0 && (status & 0x10000))))
        return

    state.nodes++
    SSOK_Expense_Win3_CheckTotalNode(acc, 0, state)
    if (IsObject(state.found) || state.stopped)
        return

    children := SSOK_Expense_MSAA_GetChildren(acc)
    if (!IsObject(children))
        return

    for _, item in children
    {
        if (state.stopped || IsObject(state.found))
            return

        if (state.nodes >= state.limit || A_TickCount > state.deadline
            || !SSOK_Expense_Active(state.target))
        {
            state.stopped := true
            return
        }

        if (item.kind = 2)
            SSOK_Expense_Win3_WalkTotalFast(item.acc, depth + 1, state)
        else
        {
            state.nodes++
            SSOK_Expense_Win3_CheckTotalNode(acc, item.id, state)
        }
    }
}

SSOK_Expense_Win3_CheckTotalNode(acc, child, state)
{
    ; 숨김 child는 이름/값 조회 자체를 생략합니다.
    childState := SSOK_Expense_MSAA_Get(acc, "State", child)
    if (childState != "" && (childState & 0x8000))
        return

    ; 대부분의 라벨은 Name에 있으므로 Name을 먼저 보고,
    ; Name이 일치하지 않을 때만 Value를 추가 조회합니다.
    name := Trim(SSOK_Expense_MSAA_Get(acc, "Name", child))
    n := SSOK_Expense_Win2_Normalize(name)
    value := ""

    if (!RegExMatch(n, "^(총원인행위액|원인행위총액|총원인행위금액|원인행위총금액)(\(원\))?$"))
    {
        value := Trim(SSOK_Expense_MSAA_Get(acc, "Value", child))
        v := SSOK_Expense_Win2_Normalize(value)
        if (!RegExMatch(v, "^(총원인행위액|원인행위총액|총원인행위금액|원인행위총금액)(\(원\))?$"))
            return
    }
    else
        value := Trim(SSOK_Expense_MSAA_Get(acc, "Value", child))

    rect := SSOK_Expense_Win2_GetRect(acc, child)

    ; 화면 밖/숨김 복제 객체가 먼저 잡히면 실제 표시 라벨을 계속 찾습니다.
    if (!IsObject(rect) && SSOK_Expense_StrictAmount(value) = "")
        return

    amount := SSOK_Expense_StrictAmount(value)
    if (amount = "" && IsObject(rect))
    {
        ; 이전 호출의 금액 객체도 사용하지 않고 현재 위치에서 새로 읽습니다.
        global SSOK_ExpenseTotalValueCache
        SSOK_ExpenseTotalValueCache := ""
        try
            amount := SSOK_Expense_Win3_AmountRightOfLabel(rect, state.target)
        catch error
        {
            SSOK_Expense_Log("win3-label-retry message=" . error.Message . " line=" . error.Line)
            return
        }
    }
    ; 빈 값이나 읽을 수 없는 복제 라벨이면 다음 후보를 계속 찾습니다.
    if (amount = "")
        return
    state.found := {acc:acc, child:child, name:name, value:value, rect:rect, amount:amount}
}

SSOK_Expense_Win3_AmountRightOfLabel(labelRect, target)
{
    global SSOK_ExpenseTotalValueCache
    if (!IsObject(labelRect) || !SSOK_Expense_Active(target))
        return ""

    cache := SSOK_ExpenseTotalValueCache
    if (IsObject(cache) && cache.target = target)
    {
        r := SSOK_Expense_Win2_GetRect(cache.hit.acc, cache.hit.child)
        if (IsObject(r) && Abs(r.cy - labelRect.cy) <= 8
            && r.x >= labelRect.x + labelRect.w - 2 && r.x <= labelRect.x + labelRect.w + 120)
        {
            value := SSOK_Expense_StrictAmount(SSOK_Expense_MSAA_Get(cache.hit.acc, "Value", cache.hit.child))
            if (value != "")
            {

                return value
            }
        }
        SSOK_ExpenseTotalValueCache := ""
    }
    ; 기존 판정과 동일하게 '같은 줄 + 라벨 오른쪽 120px 이내'만 허용합니다.
    startX := Round(labelRect.x + labelRect.w + 2)
    centerY := Round(labelRect.cy)
    yOffsets := [0, -4, 4]
    seen := {}

    Loop, 16
    {
        x := startX + (A_Index - 1) * 8
        for _, dy in yOffsets
        {
            if (!SSOK_Expense_Active(target))
                return ""

            hit := SSOK_Expense_Win3ProgressPoint(x, centerY + dy)
            if (!IsObject(hit))
                continue

            key := SSOK_Expense_MSAA_Identity(hit)
            if (key != "" && seen.HasKey(key))
                continue
            if (key != "")
                seen[key] := true

            value := SSOK_Expense_StrictAmount(SSOK_Expense_MSAA_Get(hit.acc, "Value", hit.child))
            if (value = "")
                value := SSOK_Expense_StrictAmount(SSOK_Expense_MSAA_Get(hit.acc, "Name", hit.child))
            if (value != "")
            {
                SSOK_ExpenseTotalValueCache := {target:target, hit:hit}
                return value
            }
        }
    }

    return ""
}


SSOK_Expense_Win3FindOverview(items)
{
    ; Nexacro는 '개요' 라벨과 이름 없는 실제 편집칸을 별도로 노출합니다.
    ; 지원하는 총금액 문장이 담긴 유일한 편집칸을 찾고, 복수이면 추측하지 않습니다.
    found := ""
    seen := {}
    for _, node in items
    {
        if (node.role != 42 || !RegExMatch(node.value, SSOK_Expense_Win3AmountPattern()))
            continue
        if (!SSOK_Expense_MSAA_Usable(node.acc, node.child, true))
            continue
        key := SSOK_Expense_MSAA_Identity(node)
        if (key != "" && seen.HasKey(key))
            continue
        if (key != "")
            seen[key] := true
        if (IsObject(found))
            return ""
        found := node
    }
    return found
}
SSOK_Expense_Win3_IsTotalLabel(hit)
{
    if (!IsObject(hit))
        return false
    name := SSOK_Expense_Win2_Normalize(SSOK_Expense_MSAA_Get(hit.acc, "Name", hit.child))
    value := SSOK_Expense_Win2_Normalize(SSOK_Expense_MSAA_Get(hit.acc, "Value", hit.child))
    return RegExMatch(name, "^(총원인행위액|원인행위총액|총원인행위금액|원인행위총금액)(\(원\))?$")
        || RegExMatch(value, "^(총원인행위액|원인행위총액|총원인행위금액|원인행위총금액)(\(원\))?$")
}

SSOK_Expense_Win3_RememberTotal(items, target)
{
    hits := []
    for _, node in items
    {
        if (SSOK_Expense_Win3_IsTotalLabel(node) && IsObject(node.rect))
            hits.Push(node)
    }
    if (hits.Length() = 1)
        SSOK_Expense_Win3_SaveTotalCauseCache(hits[1].rect, target)
}

SSOK_Expense_Win3Progress(target)
{
    global SSOK_ExpenseProgressVisible
    Gui, SSOKExpenseProgress:Destroy
    SSOK_ExpenseProgressVisible := false
    if (!target)
        return
    Gui, SSOKExpenseProgress:New, +AlwaysOnTop -Caption +ToolWindow +E0x20
    Gui, SSOKExpenseProgress:Color, FFE066
    Gui, SSOKExpenseProgress:Margin, 36, 26
    Gui, SSOKExpenseProgress:Font, s28 Bold c202020, Malgun Gothic
    Gui, SSOKExpenseProgress:Add, Text, w360 h58 Center +0x200, win 3 작업중
    Gui, SSOKExpenseProgress:Font, s11 Norm c404040, Malgun Gothic
    Gui, SSOKExpenseProgress:Add, Text, y+6 w360 h24 Center, 마우스를 움직이지 마세요.
    WinGetPos, x, y, w, h, ahk_id %target%
    px := Round(x + (w - 432)/2)
    py := Round(y + (h - 140)/2)
    Gui, SSOKExpenseProgress:Show, x%px% y%py% w432 h140 NoActivate
    SSOK_ExpenseProgressVisible := true
}

SSOK_Expense_Win3ProgressPoint(x, y)
{
    global SSOK_ExpenseProgressVisible
    visible := SSOK_ExpenseProgressVisible
    if (visible)
        Gui, SSOKExpenseProgress:Hide
    try
        return SSOK_Expense_MSAA_FromPointFast(x, y)
    finally
    {
        if (visible)
            Gui, SSOKExpenseProgress:Show, NoActivate
    }
}
SSOK_Expense_MSAA_PointBelongsToAddButton(hit)
{
    if !IsObject(hit)
        return false

    if (SSOK_Expense_MSAA_IsFixedAddButton(hit))
        return true

    current := hit.acc

    if (hit.child)
    {
        parentCandidate := {acc:current, child:0}
        if (SSOK_Expense_MSAA_IsFixedAddButton(parentCandidate))
            return true
    }

    Loop, 5
    {
        try
            parent := current.accParent
        catch
            break

        if !IsObject(parent)
            break

        parentCandidate := {acc:parent, child:0}
        if (SSOK_Expense_MSAA_IsFixedAddButton(parentCandidate))
            return true

        current := parent
    }

    return false
}

SSOK_Expense_ClickVisibleAddButton(button, target)
{
    if (!SSOK_Expense_Active(target) || !SSOK_Expense_MSAA_IsFixedAddButton(button))
        return false

    rect := SSOK_Expense_Win2_GetRect(button.acc, button.child)
    if (!IsObject(rect))
    {
        SSOK_Expense_Log("row-click-no-visible-rect")
        return false
    }

    ; Nexacro에서 버튼 중앙점이 내부 텍스트/자식 객체로 반환되는 경우가 있어
    ; 정중앙 1점 대신 버튼 내부의 5개 안전 지점을 확인합니다.
    points := []
    points.Push({x:Round(rect.x + rect.w*0.50), y:Round(rect.y + rect.h*0.50)})
    points.Push({x:Round(rect.x + rect.w*0.30), y:Round(rect.y + rect.h*0.50)})
    points.Push({x:Round(rect.x + rect.w*0.70), y:Round(rect.y + rect.h*0.50)})
    points.Push({x:Round(rect.x + rect.w*0.50), y:Round(rect.y + rect.h*0.35)})
    points.Push({x:Round(rect.x + rect.w*0.50), y:Round(rect.y + rect.h*0.65)})

    clickX := ""
    clickY := ""
    coveredSeen := false
    targetPointSeen := false

    for idx, p in points
    {
        if (!SSOK_Expense_Active(target))
            return false

        x := p.x
        y := p.y

        packed := (x & 0xFFFFFFFF) | ((y & 0xFFFFFFFF) << 32)
        hwnd := DllCall("WindowFromPoint", "Int64", packed, "Ptr")
        root := DllCall("GetAncestor", "Ptr", hwnd, "UInt", 2, "Ptr")

        if (root != target)
        {
            coveredSeen := true
            continue
        }

        targetPointSeen := true
        hit := SSOK_Expense_MSAA_FromPointFast(x, y)

        ; 점 조회 결과가 행추가 버튼 자체이거나 그 자식/내부 객체이면 인정합니다.
        if (SSOK_Expense_MSAA_PointBelongsToAddButton(hit))
        {
            clickX := x
            clickY := y
            SSOK_Expense_Log("row-click-point-verified index=" . idx)
            break
        }
    }

    ; 안전성 유지: 5개 지점 모두 행추가 버튼으로 확인되지 않으면 클릭하지 않습니다.
    if (clickX = "")
    {
        if (!targetPointSeen && coveredSeen)
            SSOK_Expense_Log("row-click-covered")
        else
            SSOK_Expense_Log("row-click-point-not-add-button")
        return false
    }

    if (!SSOK_Expense_Active(target))
        return false

    previousMode := A_CoordModeMouse
    try
    {
        CoordMode, Mouse, Screen
        Click, %clickX%, %clickY%
        SSOK_Expense_Log("row-visible-click-sent")
        return true
    }
    finally
    {
        CoordMode, Mouse, %previousMode%
    }
}


; ============================================================================
; SSOK 업무용 도구 - 테스트버전 Beta (별도 소형 창)
; 기존 Win+1~4 기능은 수정하지 않고 링크만 연결합니다.
; 신규 2개 기능은 현재 단계에서 Excel 2개 파일 입력 UI만 구현합니다.
; ============================================================================

SSOK_Expense_Tools_Open:
    SSOK_Expense_Tools_Show()
return

SSOKExpenseToolsGuiClose:
SSOKExpenseToolsGuiEscape:
    Gui, SSOKExpenseTools:Destroy
return

SSOK_Expense_Tools_Win1:
    if (SSOK_CardBusy || SSOK_LegacyBusy)
        return
    SSOK_LegacyBusy := true
    try {
        SSOK_Expense_Tools_ActivateTarget()
        SSOK_Expense_Run()
    } finally {
        SSOK_LegacyBusy := false
    }
return

SSOK_Expense_Tools_Win2:
    if (SSOK_CardBusy || SSOK_LegacyBusy)
        return
    SSOK_LegacyBusy := true
    try {
        SSOK_Expense_Tools_ActivateTarget()
        SSOK_Expense_Tools_RunWin2()
    } finally {
        SSOK_LegacyBusy := false
    }
return

SSOK_Expense_Tools_Win3:
    if (SSOK_CardBusy || SSOK_LegacyBusy)
        return
    SSOK_LegacyBusy := true
    try {
        SSOK_Expense_Tools_ActivateTarget()
        SSOK_Expense_Win3Overview()
    } finally {
        SSOK_LegacyBusy := false
    }
return

SSOK_Expense_Tools_Win4:
    if (SSOK_CardBusy || SSOK_LegacyBusy)
        return
    SSOK_LegacyBusy := true
    try {
        SSOK_Expense_Tools_ActivateTarget()
        Gosub, SSOK_Expense_DoWin4_KEdufine_TabSeq
    } finally {
        SSOK_LegacyBusy := false
    }
return

SSOK_Expense_Tools_BudgetDashboard:
    SSOK_Expense_BudgetDashboard_Show()
return

SSOK_Expense_Tools_CardCompare:
    ; Beta 메뉴는 닫지 않습니다.
    SSOK_Expense_CardCompare_Show()
return

SSOK_Expense_Tools_WorkPublic:
    ; Beta 메뉴는 닫지 않습니다.
    SSOK_Expense_WorkPublic_Show()
return

SSOK_Expense_Tools_Show()
{
    global SSOK_ExpenseToolsHwnd
    global SSOK_BetaReplaceX, SSOK_BetaReplaceY, SSOK_BetaReplaceW, SSOK_BetaReplaceH
    global SSOK_WorkToolsHwnd, SSOK_SidebarHwnd

    Gui, SSOKExpenseTools:Destroy
    Gui, SSOKExpenseTools:New, +AlwaysOnTop +ToolWindow +HwndSSOK_ExpenseToolsHwnd, 테스트버전 Beta
    Gui, SSOKExpenseTools:Color, F7FBFF
    Gui, SSOKExpenseTools:Font, s6.72 Bold, Malgun Gothic

    ; 기본값은 기존 업무용 도구와 같은 182px 폭.
    betaW := (SSOK_BetaReplaceW != "" && SSOK_BetaReplaceW > 0) ? SSOK_BetaReplaceW : 182
    betaH := (SSOK_BetaReplaceH != "" && SSOK_BetaReplaceH > 0) ? SSOK_BetaReplaceH : 443

    btnW := betaW - 16
    if (btnW < 130)
        btnW := 166

    Gui, SSOKExpenseTools:Add, Button, x8 y8   w%btnW% h25 +0x100 gSSOK_Expense_Tools_Win1, 간편 지출품의(win + 1)
    Gui, SSOKExpenseTools:Add, Button, x8 y39  w%btnW% h25 +0x100 gSSOK_Expense_Tools_Win2, 간편 원인행위(win + 2)
    Gui, SSOKExpenseTools:Add, Button, x8 y70  w%btnW% h25 +0x100 gSSOK_Expense_Tools_Win3, 간편 원인행위(win + 3)
    Gui, SSOKExpenseTools:Add, Button, x8 y101 w%btnW% h25 +0x100 gSSOK_Expense_Tools_Win4, 간편 원인행위(win + 4)

    ; Beta를 누르기 직전 업무용 도구의 바로 그 자리/크기 사용
    x := SSOK_BetaReplaceX
    y := SSOK_BetaReplaceY

    if (x = "" || y = "")
    {
        ; 예외적으로 위치 저장이 안 됐으면 업무용 도구 또는 사이드바 위치 사용
        if (SSOK_WorkToolsHwnd != "")
        {
            WinGetPos, wtX, wtY, wtW, wtH, ahk_id %SSOK_WorkToolsHwnd%
            if (wtX != "")
            {
                x := wtX
                y := wtY
                if (SSOK_BetaReplaceW = "")
                    betaW := wtW
                if (SSOK_BetaReplaceH = "")
                    betaH := wtH
            }
        }
    }

    if (x = "" && SSOK_SidebarHwnd != "")
    {
        WinGetPos, sideX, sideY, sideW, sideH, ahk_id %SSOK_SidebarHwnd%
        if (sideX != "")
        {
            x := sideX - betaW - 4
            y := sideY
        }
    }

    SysGet, betaWork, MonitorWorkArea
    if (x = "")
        x := betaWorkRight - betaW
    if (y = "")
        y := betaWorkTop + 80

    if (x < betaWorkLeft)
        x := betaWorkLeft
    if (x + betaW > betaWorkRight)
        x := betaWorkRight - betaW
    if (y < betaWorkTop)
        y := betaWorkTop
    if (y + betaH > betaWorkBottom)
        y := betaWorkBottom - betaH

    Gui, SSOKExpenseTools:Show, x%x% y%y% w%betaW% h%betaH%, 테스트버전 Beta
    WinSet, AlwaysOnTop, On, ahk_id %SSOK_ExpenseToolsHwnd%
}

SSOK_Expense_Tools_ActivateTarget()
{
    global SSOK_SidebarTargetHwnd

    ; Beta 창은 그대로 유지하고 실제 업무 대상 창만 활성화
    if (SSOK_SidebarTargetHwnd != "")
    {
        WinActivate, ahk_id %SSOK_SidebarTargetHwnd%
        Sleep, 140
    }
}

SSOK_Expense_Tools_RunWin2()
{
    ; 현재 Win+5 동작을 그대로 연결
    KeyWait, LWin
    KeyWait, RWin
    SendInput, {LWin up}{RWin up}{Alt up}{Ctrl up}{Shift up}
    SetKeyDelay, 80, 40
    Sleep, 150
    SendInput, {Tab 10}
    Sleep, 120
    SendInput, {Right}
    Sleep, 120
    SendInput, {Tab 1}
    Sleep, 120
    SendInput, {Down 4}
    Sleep, 120
    SendInput, {Tab 2}
    Sleep, 120
    SendInput, {Enter}
    Sleep, 900
    SendInput, 11
    Sleep, 300
    SendInput, {Enter}
}



; ============================================================================
; 예산 DashBoard
; - 근거자료: 학교회계-사업관리-사업관리카드-사업관리카드현액
; - 셀병합해제 후 다운로드한 Excel 파일을 탐색기에서 바로 끌어 놓아 분석
; - 세부사업 / 세부항목 / 원가통계비목 / 산출내역 / 세부항목담당자별 집계·정렬
; - 원인행위액·집행률·예산잔액 / 지출품의액·집행률·지출잔액 표시
; - 산출내역의 (수)/(목)은 목적재원, 나머지는 일반재원, (통합**)은 통합교부사업으로 별도 관리
; - 소계/합계/총계 행은 중복 집계에서 제외하고 실제 산출내역 행만 합산
; - 원본 총계 검증, 집행잔액, 초과집행 필터, 0원 제외, 검색, 정렬, 표 복사 지원
; ============================================================================

SSOKBudgetDashboardGuiDropFiles:
    SSOK_Expense_BudgetDashboard_HandleDrop(A_GuiEvent, A_GuiControl)
return

SSOKBudgetDashboardGuiClose:
SSOKBudgetDashboardGuiEscape:
    SetTimer, SSOK_Expense_BudgetDashboard_RefreshDeferred, Off
    Gui, SSOKBudgetDashboard:Destroy
return

SSOK_Expense_BudgetDashboard_Clear:
    SSOK_BudgetDashboardParsed := ""
    SSOK_BudgetDashboardFilePath := ""
    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardFileDrop, 사업관리카드(현액) 또는 집행실적 xls / xlsx 파일을 여기에 붙여 놓아주세요
    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardStatus, 탐색기에서 셀병합해제한 Excel 파일을 위 영역으로 끌어 놓아주세요.
return

SSOK_Expense_BudgetDashboard_ExportExe:
    SSOK_Expense_BudgetDashboard_CreateExe()
return

SSOK_Expense_BudgetDashboard_DownloadsFolder()
{
    ; Resolve the Windows Downloads known folder, including a relocated folder.
    VarSetCapacity(folderId, 16, 0)
    DllCall("ole32\CLSIDFromString", "WStr", "{374DE290-123F-4565-9164-39C4925E467B}", "Ptr", &folderId)
    pathPtr := 0
    result := DllCall("shell32\SHGetKnownFolderPath", "Ptr", &folderId, "UInt", 0, "Ptr", 0, "PtrP", pathPtr)
    if (result = 0 && pathPtr)
    {
        folder := StrGet(pathPtr, "UTF-16")
        DllCall("ole32\CoTaskMemFree", "Ptr", pathPtr)
        return folder
    }
    EnvGet, profileDir, USERPROFILE
    return profileDir . "\Downloads"
}

SSOK_Expense_BudgetDashboard_CreateExe()
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardFilePath
    if (!IsObject(SSOK_BudgetDashboardParsed) || !SSOK_BudgetDashboardParsed.rows.Length())
    {
        MsgBox, 48, 예산 Dashboard, 먼저 예산 데이터를 불러와 주세요.
        return false
    }
    FormatTime, stamp,, yyyyMMdd_HHmmss
    FileSelectFile, outputPath, S16, % SSOK_Expense_BudgetDashboard_DownloadsFolder() . "\예산Dashboard_" . stamp . ".exe", 배포용 EXE 만들기, 실행 파일 (*.exe)
    if (outputPath = "")
        return false
    if !RegExMatch(outputPath, "i)\.exe$")
        outputPath .= ".exe"
    try
    {
        SSOK_Expense_BudgetDashboard_BuildExe(outputPath)
        MsgBox, 64, 예산 Dashboard, % "배포용 EXE를 만들었습니다.`n`n" . outputPath . "`n`n이 파일 하나를 전달하면 됩니다. 생성 시점의 전체 예산 데이터가 포함되어 있습니다."
        return true
    }
    catch e
    {
        MsgBox, 48, 예산 Dashboard, % "EXE 생성 실패:`n" . e.Message
        return false
    }
}

SSOK_Expense_BudgetDashboard_FileDate(filePath)
{
    SplitPath, filePath, name
    if !RegExMatch(name, "(?<!\d)(20\d{2})(\d{2})(\d{2})", m)
        if !RegExMatch(name, "(?<!\d)(20\d{2})[.\-_](\d{1,2})[.\-_](\d{1,2})(?!\d)", m)
            return ""
    year := m1 + 0, month := m2 + 0, day := m3 + 0
    days := [31, (Mod(year, 400) = 0 || (Mod(year, 4) = 0 && Mod(year, 100) != 0)) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    if (month < 1 || month > 12 || day < 1 || day > days[month])
        return ""
    return year . "." . month . "." . day . "."
}

SSOK_Expense_BudgetDashboard_Title()
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardStandalone, SSOK_BudgetDashboardFilePath
    p := SSOK_BudgetDashboardParsed
    if (!SSOK_BudgetDashboardStandalone || p.institution = "")
    {
        institution := ""
        if IsFunc("SSOK_GetOrgName")
            institution := Trim(Func("SSOK_GetOrgName").Call())
        if (institution = "" && !SSOK_BudgetDashboardStandalone)
            IniRead, institution, % A_ScriptDir . "\ssok.ini", MajorTodos, OrgName, %A_Space%
        if (Trim(institution) != "")
            p.institution := Trim(institution)
    }
    fileDate := SSOK_Expense_BudgetDashboard_FileDate(SSOK_BudgetDashboardFilePath)
    if (fileDate != "")
    {
        p.referenceDate := fileDate
        p.fiscalYear := SubStr(fileDate, 1, 4)
    }
    if !RegExMatch(p.fiscalYear, "^20\d{2}$")
        p.fiscalYear := A_YYYY
    title := (p.institution != "" ? p.institution . " " : "") . p.fiscalYear . "년 학교회계 예산 Dashboard"
    return title . (p.referenceDate != "" ? "  (기준일자: " . p.referenceDate . ")" : "")
}

SSOK_Expense_BudgetDashboard_SnapshotXml()
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardFilePath
    SSOK_Expense_BudgetDashboard_Title()
    SplitPath, SSOK_BudgetDashboardFilePath, sourceName
    FormatTime, created,, yyyy-MM-dd HH:mm:ss
    xml := "<budget version=""1""><source>" . SSOK_Expense_BudgetDashboard_XmlText(sourceName) . "</source><created>" . created . "</created><summary>"
    for key, value in SSOK_BudgetDashboardParsed
        if (key != "rows" && !IsObject(value))
            xml .= "<field name=""" . key . """>" . SSOK_Expense_BudgetDashboard_XmlText(value) . "</field>"
    xml .= "</summary><rows>"
    for _, row in SSOK_BudgetDashboardParsed.rows
    {
        xml .= "<row>"
        for key, value in row
            xml .= "<field name=""" . key . """>" . SSOK_Expense_BudgetDashboard_XmlText(value) . "</field>"
        xml .= "</row>"
    }
    return xml . "</rows></budget>"
}

SSOK_Expense_BudgetDashboard_LoadSnapshot(xml)
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardFilePath
    doc := ComObjCreate("Msxml2.DOMDocument.6.0")
    doc.async := false
    doc.resolveExternals := false
    doc.setProperty("ProhibitDTD", true)
    if !doc.loadXML(xml)
        throw Exception("내장 예산 데이터를 읽을 수 없습니다.")
    if (doc.documentElement.nodeName != "budget" || doc.documentElement.getAttribute("version") != "1")
        throw Exception("지원하지 않는 예산 데이터 형식입니다.")
    parsed := {rows:[]}
    for node in doc.selectNodes("/budget/summary/field")
        parsed[node.getAttribute("name")] := node.text
    for node in doc.selectNodes("/budget/rows/row")
    {
        row := {}
        for field in node.selectNodes("field")
            row[field.getAttribute("name")] := field.text
        if (row.resourceType = "일반재원")
        {
            row.generalCategory := SSOK_Expense_BudgetDashboard_GetGeneralCategory(row.calc)
            row.generalGroupName := SSOK_Expense_BudgetDashboard_GetGeneralGroupName(row.calc, row.generalCategory)
        }
        parsed.rows.Push(row)
    }
    if (!parsed.rows.Length() || parsed.rows.Length() != parsed.rowCount)
        throw Exception("내장 예산 데이터의 행 수가 일치하지 않습니다.")
    SSOK_BudgetDashboardParsed := parsed
    ; Keep exports independent of the sender's original folder.
    SSOK_BudgetDashboardFilePath := A_Desktop . "\" . doc.selectSingleNode("/budget/source").text
    return doc.selectSingleNode("/budget/created").text
}

SSOK_Expense_BudgetDashboard_ReadEmbeddedSnapshot()
{
    module := DllCall("GetModuleHandle", "Ptr", 0, "Ptr")
    resource := DllCall("FindResourceW", "Ptr", module, "WStr", "SSOK_BUDGET_DATA", "Ptr", 10, "Ptr")
    if (!resource)
        throw Exception("예산 데이터가 없는 실행 파일입니다. Dashboard에서 배포용 EXE를 만들어 주세요.")
    size := DllCall("SizeofResource", "Ptr", module, "Ptr", resource, "UInt")
    loaded := DllCall("LoadResource", "Ptr", module, "Ptr", resource, "Ptr")
    data := DllCall("LockResource", "Ptr", loaded, "Ptr")
    if (!data || !size)
        throw Exception("내장 예산 데이터를 읽을 수 없습니다.")
    return StrGet(data, size, "UTF-8")
}

SSOK_Expense_BudgetDashboard_BuildExe(outputPath)
{
    global SSOK_BudgetDashboardStandalone
    if (outputPath = A_ScriptFullPath)
        throw Exception("실행 중인 프로그램과 다른 파일 이름을 선택해 주세요.")
    SplitPath, outputPath,, outputDir
    if (!InStr(FileExist(outputDir), "D"))
        throw Exception("저장 폴더를 찾을 수 없습니다.")
    ; Update resources in the local temp folder before publishing the finished EXE.
    staged := A_Temp . "\SSOK_Budget_" . DllCall("GetCurrentProcessId") . "_" . A_TickCount . ".exe"
    update := 0
    stage := "실행 파일 준비"
    try
    {
        if (SSOK_BudgetDashboardStandalone)
        {
            FileCopy, %A_ScriptFullPath%, %staged%, 0
            if ErrorLevel
                throw Exception("실행 파일을 복사할 수 없습니다.")
        }
        else if (!A_IsCompiled)
        {
            viewerPath := A_ScriptDir . "\ssok_budget.exe"
            if !FileExist(viewerPath)
                throw Exception("Dashboard 전용 실행 파일이 없습니다: " . viewerPath)
            FileCopy, %viewerPath%, %staged%, 0
            if ErrorLevel
                throw Exception("Dashboard 전용 실행 파일을 복사할 수 없습니다: " . viewerPath)
        }
        else
        {
            FileInstall, ssok_budget.exe, %staged%, 0
            if ErrorLevel
                throw Exception("Dashboard 전용 실행 파일을 찾거나 복사할 수 없습니다.")
        }
        stage := "예산 데이터 변환"
        xml := SSOK_Expense_BudgetDashboard_SnapshotXml()
        size := StrPut(xml, "UTF-8") - 1
        VarSetCapacity(buffer, size + 1, 0)
        StrPut(xml, &buffer, size + 1, "UTF-8")
        stage := "EXE 데이터 영역 열기"
        update := DllCall("BeginUpdateResourceW", "WStr", staged, "Int", false, "Ptr")
        if (!update)
            throw Exception("EXE 데이터 영역을 열 수 없습니다. (" . A_LastError . ")")
        stage := "EXE에 예산 데이터 넣기"
        if !DllCall("UpdateResourceW", "Ptr", update, "Ptr", 10, "WStr", "SSOK_BUDGET_DATA", "UShort", 0, "Ptr", &buffer, "UInt", size)
            throw Exception("EXE에 데이터를 넣을 수 없습니다. (" . A_LastError . ")")
        stage := "EXE 데이터 저장"
        saved := DllCall("EndUpdateResourceW", "Ptr", update, "Int", false)
        saveError := A_LastError
        update := 0
        if (!saved)
            throw Exception("EXE 데이터 저장에 실패했습니다. (Windows 오류 " . saveError . ")`n예산 데이터 크기: " . size . " bytes`n임시 파일: " . staged)
        stage := "완성된 EXE 저장"
        if !DllCall("MoveFileExW", "WStr", staged, "WStr", outputPath, "UInt", 0xB)
            throw Exception("EXE를 저장할 수 없습니다. 파일이 실행 중인지 확인해 주세요. (" . A_LastError . ")")
        return true
    }
    catch e
    {
        throw Exception(stage . " 단계 실패`n" . e.Message . "`n위치: " . e.What . " (줄 " . e.Line . ")`n저장 파일: " . outputPath . "`n작업 폴더: " . A_WorkingDir, -1, e.Extra)
    }
    finally
    {
        if (update)
            DllCall("EndUpdateResourceW", "Ptr", update, "Int", true)
        ; Only remove our exact staging file, never the destination.
        if FileExist(staged)
            FileDelete, %staged%
    }
}


SSOK_Expense_BudgetDashboard_BackToInput:
    SSOK_Expense_BudgetDashboard_Show()
return

SSOK_Expense_BudgetDashboard_Refresh:
    SetTimer, SSOK_Expense_BudgetDashboard_RefreshDeferred, -180
return

SSOK_Expense_BudgetDashboard_RefreshDeferred:
    SSOK_Expense_BudgetDashboard_RefreshAll()
return

SSOK_Expense_BudgetDashboard_ResourceViewRefresh:
    SSOK_Expense_BudgetDashboard_RefreshResourceControl(A_GuiControl)
return

SSOK_Expense_BudgetDashboard_CopyView:
    SSOK_Expense_BudgetDashboard_CopyCurrentView()
return

SSOK_Expense_BudgetDashboard_ExportOverall:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardMainLV", "전체현황"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|목적재원|일반재원|담당자"
        , "SSOK_BudgetDashboardListStatus")
return

SSOK_Expense_BudgetDashboard_ExportPurposeUser:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardPurposeUserLV", "목적재원_수익자"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardPurposeUserStatus")
return

SSOK_Expense_BudgetDashboard_ExportPurposeAll:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardPurposeAllLV", "목적재원_전체"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardPurposeAllStatus")
return

SSOK_Expense_BudgetDashboard_ExportPurposeProject:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardPurposeProjectLV", "목적재원_목적사업"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardPurposeProjectStatus")
return

SSOK_Expense_BudgetDashboard_ExportPurposeNational:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardPurposeNationalLV", "목적재원_국고보조금"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardPurposeNationalStatus")
return

SSOK_Expense_BudgetDashboard_ExportGeneralAll:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardGeneralAllLV", "일반재원_전체"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardGeneralAllStatus")
return

SSOK_Expense_BudgetDashboard_ExportGeneralFuture:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardFutureLV", "일반재원_미래"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardFutureStatus")
return

SSOK_Expense_BudgetDashboard_ExportGeneralSpecial:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardSpecialLV", "일반재원_특성"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardSpecialStatus")
return

SSOK_Expense_BudgetDashboard_ExportGeneralIntegrated:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardIntegratedLV", "일반재원_통합"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardIntegratedStatus")
return

SSOK_Expense_BudgetDashboard_ExportGeneralPlain:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardGeneralLV", "일반재원_일반"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardGeneralStatus")
return

SSOK_Expense_BudgetDashboard_ExportWorkAll:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardWorkAllLV", "업무추진비_전체"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardWorkAllStatus")
return

SSOK_Expense_BudgetDashboard_ExportWorkGeneral:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardWorkGeneralLV", "업무추진비_일반재원"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardWorkGeneralStatus")
return

SSOK_Expense_BudgetDashboard_ExportWorkPurpose:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardWorkPurposeLV", "업무추진비_목적재원"
        , "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자"
        , "SSOK_BudgetDashboardWorkPurposeStatus")
return

SSOK_Expense_BudgetDashboard_ExportOver:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardOverLV", "초과집행_관리"
        , "상태|재원|세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)", "SSOK_BudgetDashboardOverStatus")
return

SSOK_Expense_BudgetDashboard_BuildOverEntries()
{
    global SSOK_BudgetDashboardParsed
    affected := {}, groups := {}, entries := []
    for _, row in SSOK_Expense_BudgetDashboard_FilterRows()
    {
        key := row.business . Chr(30) . row.subItem . Chr(30) . row.cost
        if (row.commit > row.current)
            affected[key] := true
    }
    for _, row in SSOK_Expense_BudgetDashboard_FilterRows()
    {
        key := row.business . Chr(30) . row.subItem . Chr(30) . row.cost
        if !affected.HasKey(key)
            continue
        if !groups.HasKey(key)
            groups[key] := []
        groups[key].Push(row)
    }
    for _, group in groups
        for _, row in group
            entries.Push(row)
    return entries
}

SSOK_Expense_BudgetDashboard_FillOver()
{
    GuiControlGet, view, SSOKBudgetDashboard:, SSOK_BudgetDashboardOverView
    details := SSOK_Expense_BudgetDashboard_BuildOverEntries()
    entries := view = "산출내역별" ? details : SSOK_Expense_BudgetDashboard_BuildEntries(view, "전체", false, details)
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, SSOK_BudgetDashboardOverLV
    GuiControl, SSOKBudgetDashboard:-Redraw, SSOK_BudgetDashboardOverLV
    LV_Delete()
    current := 0, commit := 0, paid := 0, overCount := 0, excess := 0
    for _, row in entries
    {
        isOver := row.commit > row.current
        LV_Add("", isOver ? "초과" : "관련", row.resourceType
            , view = "원가통계비목별" ? "" : row.business
            , view = "세부사업별" || view = "원가통계비목별" ? "" : row.subItem
            , view = "산출내역별" ? row.calc : ""
            , view = "원가통계비목별" || view = "산출내역별" ? row.cost : ""
            , SSOK_Expense_FormatNumber(row.current), SSOK_Expense_FormatNumber(row.commit), SSOK_Expense_FormatNumber(row.paid), SSOK_Expense_FormatNumber(row.commit - row.paid), SSOK_Expense_FormatNumber(row.current - row.commit), SSOK_Expense_BudgetDashboard_FormatRate(row.current, row.commit))
        current += row.current, commit += row.commit, paid += row.paid
        if (isOver)
            overCount++, excess += row.commit - row.current
    }
    widths := [65,75,120,140,210,110,100,110,100,110,120,105]
    for index, width in widths
        LV_ModifyCol(index, (index >= 7 ? "Right " : "") . width)
    SSOK_Expense_BudgetDashboard_SetTopSummary("SSOK_BudgetDashboardOverLV", 7, current, commit, paid)
    status := "초과 " . overCount . "건 / 초과금액 " . SSOK_Expense_FormatNumber(excess) . "원 / 관련 포함 " . entries.Length() . "건. 상단 합계는 관련 내역까지 포함합니다."
    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardOverStatus, %status%
    GuiControl, SSOKBudgetDashboard:+Redraw, SSOK_BudgetDashboardOverLV
    SSOK_Expense_BudgetDashboard_UpdateColors("SSOK_BudgetDashboardOverLV")
}

SSOK_Expense_BudgetDashboard_CostRefresh:
    SSOK_Expense_BudgetDashboard_FillCost()
return

SSOK_Expense_BudgetDashboard_ExportCost:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardCostLV", "원가통계비목별_합계"
        , "원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|목적재원|일반재원", "SSOK_BudgetDashboardCostStatus")
return

SSOK_Expense_BudgetDashboard_FillCost()
{
    global SSOK_BudgetDashboardCostResource, SSOK_BudgetDashboardCostSort
    Gui, SSOKBudgetDashboard:Submit, NoHide
    entries := SSOK_Expense_BudgetDashboard_BuildEntries("원가통계비목별", SSOK_BudgetDashboardCostResource, true)
    SSOK_Expense_BudgetDashboard_SortEntries(entries, SSOK_BudgetDashboardCostSort)
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, SSOK_BudgetDashboardCostLV
    GuiControl, SSOKBudgetDashboard:-Redraw, SSOK_BudgetDashboardCostLV
    LV_Delete()
    current := 0, commit := 0, paid := 0
    purpose := 0, general := 0
    for _, entry in entries
    {
        LV_Add("", entry.label, SSOK_Expense_FormatNumber(entry.current), SSOK_Expense_FormatNumber(entry.commit), SSOK_Expense_FormatNumber(entry.paid), SSOK_Expense_FormatNumber(entry.commit - entry.paid), SSOK_Expense_FormatNumber(entry.current - entry.commit), SSOK_Expense_BudgetDashboard_FormatRate(entry.current, entry.commit)
            , SSOK_Expense_FormatNumber(entry.settle), SSOK_Expense_FormatNumber(entry.general))
        purpose += entry.settle, general += entry.general
        current += entry.current, commit += entry.commit, paid += entry.paid
    }
    SSOK_Expense_BudgetDashboard_SetTopSummary("SSOK_BudgetDashboardCostLV", 2, current, commit, paid, purpose, general)
    LV_ModifyCol(1, 300)
    Loop, 9
        LV_ModifyCol(A_Index + 1, "Right 120")
    GuiControl, SSOKBudgetDashboard:+Redraw, SSOK_BudgetDashboardCostLV
    summary := SSOK_Expense_BudgetDashboard_MakeDetailedSummary(SSOK_BudgetDashboardCostResource . " 합계", entries.Length(), current, commit, paid)
    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardCostStatus, %summary%
    SSOK_Expense_BudgetDashboard_UpdateColors("SSOK_BudgetDashboardCostLV")
}

SSOK_Expense_BudgetDashboard_Show()
{
    global SSOK_BudgetDashboardHwnd, SSOK_BudgetDashboardFilePath
    global SSOK_BudgetDashboardFileDrop, SSOK_BudgetDashboardStatus

    Gui, SSOKBudgetDashboard:Destroy
    Gui, SSOKBudgetDashboard:New, -ToolWindow +MinimizeBox +HwndSSOK_BudgetDashboardHwnd, 업무용도구 - 예산 DashBoard
    SSOK_Expense_BudgetDashboard_SetIcon(SSOK_BudgetDashboardHwnd)
    Gui, SSOKBudgetDashboard:Margin, 20, 18
    Gui, SSOKBudgetDashboard:Color, F7FBFF

    Gui, SSOKBudgetDashboard:Font, s13 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x20 y16 w820 h30 c005BAC, 업무용도구 - 예산 DashBoard

    Gui, SSOKBudgetDashboard:Font, s10 Bold, Malgun Gothic
    fileDisplay := FileExist(SSOK_BudgetDashboardFilePath) ? SSOK_BudgetDashboardFilePath : "사업관리카드(현액) 또는 집행실적 xls / xlsx 파일을 여기에 붙여 놓아주세요"
    Gui, SSOKBudgetDashboard:Add, Text, x20 y58 w820 h116 +Border Center 0x200 vSSOK_BudgetDashboardFileDrop c555555, %fileDisplay%

    Gui, SSOKBudgetDashboard:Font, s9 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x20 y194 w820 h24 c555555, 자료출처: 학교회계-사업관리-사업관리카드-사업관리카드현액
    Gui, SSOKBudgetDashboard:Add, Text, x20 y220 w820 h24 c555555, * 셀병합해제한 엑셀 파일을 다운로드 합니다.
    Gui, SSOKBudgetDashboard:Add, Text, x20 y246 w820 h1 Hidden vSSOK_BudgetDashboardStatus,

    Gui, SSOKBudgetDashboard:Add, Button, x20 y258 w150 h38 gSSOK_Expense_BudgetDashboard_Clear, 초기화

    Gui, SSOKBudgetDashboard:Show, w860 h318 Center, 업무용도구 - 예산 DashBoard
}

SSOK_Expense_BudgetDashboard_HandleDrop(dropText, targetControl := "")
{
    global SSOK_BudgetDashboardFilePath

    files := SSOK_Expense_BudgetDashboard_DropExcelFiles(dropText)
    if (!IsObject(files) || !files.Length())
    {
        MsgBox, 48, 예산 DashBoard, Excel 파일(.xlsx/.xlsm/.xls)만 끌어 놓을 수 있습니다.
        return
    }

    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardFileDrop, % SSOK_BudgetDashboardFilePath
    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardFileDrop, 파일을 읽고 분석하고 있습니다...

    SSOK_Expense_BudgetDashboard_LoadFile(files[1])
}

SSOK_Expense_BudgetDashboard_DropExcelFiles(dropText)
{
    files := []
    normalized := StrReplace(dropText . "", "`r`n", "`n")
    normalized := StrReplace(normalized, "`r", "`n")

    for _, raw in StrSplit(normalized, "`n")
    {
        path := Trim(raw, " `t" . Chr(34))
        if (path = "")
            continue
        if !RegExMatch(path, "i)\.(xlsx|xlsm|xls)$")
            continue
        if FileExist(path)
            files.Push(path)
    }

    return files
}

SSOK_Expense_BudgetDashboard_LoadFile(filePath)
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardFilePath

    if (filePath = "" || !FileExist(filePath))
    {
        MsgBox, 48, 예산 DashBoard, 사업관리카드(현액) Excel 파일을 찾을 수 없습니다.
        return false
    }

    if !RegExMatch(filePath, "i)\.(xlsx|xlsm|xls)$")
    {
        MsgBox, 48, 예산 DashBoard, Excel 파일(.xlsx/.xlsm/.xls)만 사용할 수 있습니다.
        return false
    }

    parsed := ""
    errMsg := ""
    if !SSOK_Expense_BudgetDashboard_ReadExcel(filePath, parsed, errMsg)
    {
        GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardFileDrop, 분석 실패 - 다른 예산 Excel 파일을 여기에 놓아주세요
        if (errMsg = "")
            errMsg := "사업관리카드(현액) 파일을 분석하지 못했습니다."
        MsgBox, 48, 예산 DashBoard, %errMsg%
        return false
    }

    SSOK_BudgetDashboardFilePath := filePath
    SSOK_BudgetDashboardParsed := parsed
    SSOK_Expense_BudgetDashboard_ShowDashboard()
    return true
}

SSOK_Expense_BudgetDashboard_ReadExcel(filePath, ByRef parsed, ByRef errMsg)
{
    parsed := ""
    errMsg := ""
    xl := ""
    book := ""
    selectedSheet := ""
    stage := "Excel 실행"
    success := false

    try
    {
        xl := ComObjCreate("Excel.Application")
        xl.Visible := false
        xl.DisplayAlerts := false
        try xl.EnableEvents := false
        try xl.AskToUpdateLinks := false
        try xl.ScreenUpdating := false
        try xl.AutomationSecurity := 3

        stage := "파일 열기"
        book := xl.Workbooks.Open(filePath, 0, true)

        stage := "사업관리카드 머리글 찾기"
        sheetCount := book.Worksheets.Count
        Loop, %sheetCount%
        {
            ws := book.Worksheets.Item(A_Index)
            if SSOK_Expense_BudgetDashboard_FindHeader(ws
                , headerRow, lastRow
                , colBusiness, colSubItem, colCost, colCalc
                , colCurrent, colDraft, colCommit, colPaid
                , colSettle, colGeneral, colManager)
            {
                selectedSheet := ws
                break
            }
        }

        if !IsObject(selectedSheet)
        {
            errMsg := "사업관리카드(현액) 표 머리글을 찾지 못했습니다.`n`n"
                . "필수 열: 세부사업, 세부항목, 원가통계비목, 산출내역, 예산현액(A), 지출품의액, 원인행위액(B), 지급액(C)`n"
                . "* 셀병합해제 후 다운로드한 파일인지 확인해 주세요."
        }
        else
        {
            stage := "예산 자료 집계"
            if SSOK_Expense_BudgetDashboard_ReadSheet(selectedSheet
                , headerRow, lastRow
                , colBusiness, colSubItem, colCost, colCalc
                , colCurrent, colDraft, colCommit, colPaid
                , colSettle, colGeneral, colManager
                , parsed, readErr)
            {
                success := true
            }
            else
            {
                errMsg := readErr
            }
        }
    }
    catch e
    {
        errMsg := "예산 Dashboard 분석 중 오류가 발생했습니다.`n`n단계: " . stage . "`n" . e.Message
    }

    if IsObject(book)
        try book.Close(false)
    if IsObject(xl)
        try xl.Quit()

    return success
}

SSOK_Expense_BudgetDashboard_FindHeader(ws, ByRef headerRow, ByRef lastRow, ByRef colBusiness, ByRef colSubItem, ByRef colCost, ByRef colCalc, ByRef colCurrent, ByRef colDraft, ByRef colCommit, ByRef colPaid, ByRef colSettle, ByRef colGeneral, ByRef colManager)
{
    headerRow := 0
    lastRow := 0
    colBusiness := 0
    colSubItem := 0
    colCost := 0
    colCalc := 0
    colCurrent := 0
    colDraft := 0
    colCommit := 0
    colPaid := 0
    colSettle := 0
    colGeneral := 0
    colManager := 0

    try used := ws.UsedRange
    catch
        return false

    if !IsObject(used)
        return false

    try startRow := used.Row
    catch
        startRow := 1
    try startCol := used.Column
    catch
        startCol := 1
    try rowCount := used.Rows.Count
    catch
        return false
    try colCount := used.Columns.Count
    catch
        return false

    if (rowCount < 1 || colCount < 1)
        return false

    lastRow := startRow + rowCount - 1
    lastCol := startCol + colCount - 1
    scanLastRow := startRow + 29
    if (scanLastRow > lastRow)
        scanLastRow := lastRow
    scanLastCol := lastCol
    if (scanLastCol > lastCol)
        scanLastCol := lastCol

    rowTotal := scanLastRow - startRow + 1
    Loop, %rowTotal%
    {
        r := startRow + A_Index - 1
        tmpBusiness := 0
        tmpSubItem := 0
        tmpCost := 0
        tmpCalc := 0
        tmpCurrent := 0
        tmpDraft := 0
        tmpCommit := 0
        tmpPaid := 0
        tmpSettle := 0
        tmpGeneral := 0
        tmpManager := 0

        colTotal := scanLastCol - startCol + 1
        Loop, %colTotal%
        {
            c := startCol + A_Index - 1
            cellText := SSOK_Expense_BudgetDashboard_GetCellText(ws, r, c)
            key := SSOK_Expense_BudgetDashboard_HeaderKey(cellText)

            if (key = "세부사업")
                tmpBusiness := c
            else if (key = "세부항목")
                tmpSubItem := c
            else if ((key = "원가통계비목" || key = "원가통계비목명"))
                tmpCost := c
            else if (key = "산출내역")
                tmpCalc := c
            else if InStr(key, "예산현액")
                tmpCurrent := c
            else if InStr(key, "지출품의액")
                tmpDraft := c
            else if (InStr(key, "원인행위액") || InStr(key, "원인행위금액"))
                tmpCommit := c
            else if (InStr(key, "지급액") || InStr(key, "지출금액"))
                tmpPaid := c
            else if (key = "정산재원")
                tmpSettle := c
            else if (key = "일반재원")
                tmpGeneral := c
            else if InStr(key, "세부항목담당자")
                tmpManager := c
        }

        if (tmpBusiness && tmpCost && tmpCalc && tmpCurrent && tmpCommit && tmpPaid)
        {
            headerRow := r
            colBusiness := tmpBusiness
            colSubItem := tmpSubItem
            colCost := tmpCost
            colCalc := tmpCalc
            colCurrent := tmpCurrent
            colDraft := tmpDraft
            colCommit := tmpCommit
            colPaid := tmpPaid
            colSettle := tmpSettle
            colGeneral := tmpGeneral
            colManager := tmpManager
            return true
        }
    }

    return false
}

SSOK_Expense_BudgetDashboard_ReadSheet(ws, headerRow, lastRow, colBusiness, colSubItem, colCost, colCalc, colCurrent, colDraft, colCommit, colPaid, colSettle, colGeneral, colManager, ByRef parsed, ByRef errMsg)
{
    errMsg := ""
    rows := []
    totalCurrent := 0
    totalDraft := 0
    totalCommit := 0
    totalPaid := 0
    totalPurpose := 0
    totalGeneral := 0
    totalPurposeCommit := 0
    totalGeneralCommit := 0
    totalPurposePaid := 0
    totalGeneralPaid := 0
    overCount := 0

    ; 목적재원 세부 구분
    purposeUserCurrent := 0
    purposeUserCommit := 0
    purposeUserPaid := 0
    purposeProjectCurrent := 0
    purposeProjectCommit := 0
    purposeProjectPaid := 0
    purposeNationalCurrent := 0
    purposeNationalCommit := 0
    purposeNationalPaid := 0

    ; 일반재원 세부 구분
    generalIntegratedCurrent := 0
    generalIntegratedCommit := 0
    generalIntegratedPaid := 0
    generalFutureCurrent := 0
    generalFutureCommit := 0
    generalFuturePaid := 0
    generalSpecialCurrent := 0
    generalSpecialCommit := 0
    generalSpecialPaid := 0
    generalPlainCurrent := 0
    generalPlainCommit := 0
    generalPlainPaid := 0

    sourceTotalFound := false
    sourceCurrent := 0
    sourceDraft := 0
    sourceCommit := 0
    sourcePaid := 0
    sourcePurpose := 0
    sourceGeneral := 0

    lastBusiness := ""
    lastSubItem := ""
    lastCost := ""
    lastManager := ""

    dataCount := lastRow - headerRow
    if (dataCount < 1)
    {
        errMsg := "사업관리카드에 집계할 자료가 없습니다."
        return false
    }

    Loop, %dataCount%
    {
        r := headerRow + A_Index

        rawBusiness := SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colBusiness)
        rawSubItem := colSubItem ? SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colSubItem) : ""
        rawCost := SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colCost)
        rawCalc := SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colCalc)
        rawManager := colManager ? SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colManager) : ""

        marker := SSOK_Expense_BudgetDashboard_HeaderKey(rawBusiness . rawSubItem . rawCost . rawCalc)

        if InStr(marker, "총계")
        {
            sourceTotalFound := true
            sourceCurrent := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colCurrent))
            sourceDraft := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colDraft))
            sourceCommit := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colCommit))
            sourcePaid := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colPaid))
            sourcePurpose := colSettle ? SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colSettle)) : 0
            sourceGeneral := colGeneral ? SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colGeneral)) : 0
        }

        ; 소계/합계/총계는 실제 산출내역을 다시 합친 행이므로 중복 집계에서 제외합니다.
        if (InStr(marker, "소계") || InStr(marker, "합계") || InStr(marker, "총계"))
            continue

        if (rawBusiness != "")
            lastBusiness := rawBusiness
        if (rawSubItem != "")
            lastSubItem := rawSubItem
        if (rawCost != "")
            lastCost := rawCost
        if (rawManager != "")
            lastManager := rawManager

        business := (rawBusiness != "") ? rawBusiness : lastBusiness
        subItem := (rawSubItem != "") ? rawSubItem : lastSubItem
        cost := (rawCost != "") ? rawCost : lastCost
        calc := rawCalc
        manager := (rawManager != "") ? rawManager : lastManager

        ; 실제 산출내역 행만 대시보드 원자료로 사용합니다.
        if (calc = "" || cost = "")
            continue

        if (SSOK_Expense_BudgetDashboard_HeaderKey(business) = "세부사업"
            || SSOK_Expense_BudgetDashboard_HeaderKey(calc) = "산출내역")
            continue

        current := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colCurrent))
        draft := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colDraft))
        commit := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colCommit))
        paid := SSOK_Expense_BudgetDashboard_ParseNumber(SSOK_Expense_BudgetDashboard_GetCellText(ws, r, colPaid))
        rate := (current != 0) ? (commit / current * 100) : ((commit > 0) ? 1000000000 : 0)
        paidRate := (current != 0) ? (paid / current * 100) : ((paid > 0) ? 1000000000 : 0)

        ; 재원 구분은 산출내역 표기를 기준으로 합니다.
        ; 목적재원: (수), (목), (목**) / 국고사업은 목적재원 중 세부사업 또는 세부항목에 [국고]가 있는 항목
        ; 일반재원: 목적재원 외 전체 / (통합**), (미래**), (미), (특성*)는 각각 별도 구분
        purposeCategory := SSOK_Expense_BudgetDashboard_GetPurposeCategory(business, subItem, calc)
        if (purposeCategory != "")
        {
            resourceType := "목적재원"
            generalCategory := ""
            generalGroupName := ""
        }
        else
        {
            resourceType := "일반재원"
            generalCategory := SSOK_Expense_BudgetDashboard_GetGeneralCategory(calc)
            generalGroupName := SSOK_Expense_BudgetDashboard_GetGeneralGroupName(calc, generalCategory)
        }

        purposeCurrent := (resourceType = "목적재원") ? current : 0
        generalCurrent := (resourceType = "일반재원") ? current : 0
        purposeCommit := (resourceType = "목적재원") ? commit : 0
        generalCommit := (resourceType = "일반재원") ? commit : 0
        purposePaid := (resourceType = "목적재원") ? paid : 0
        generalPaid := (resourceType = "일반재원") ? paid : 0

        rows.Push({business:business
            , subItem:subItem
            , cost:cost
            , calc:calc
            , manager:manager
            , current:current
            , draft:draft
            , commit:commit
            , paid:paid
            , rate:rate
            , paidRate:paidRate
            , resourceType:resourceType
            , purposeCategory:purposeCategory
            , generalCategory:generalCategory
            , generalGroupName:generalGroupName
            , settle:purposeCurrent
            , general:generalCurrent
            , settleCommit:purposeCommit
            , generalCommit:generalCommit
            , settlePaid:purposePaid
            , generalPaid:generalPaid})

        totalCurrent += current
        totalDraft += draft
        totalCommit += commit
        totalPaid += paid
        totalPurpose += purposeCurrent
        totalGeneral += generalCurrent
        totalPurposeCommit += purposeCommit
        totalGeneralCommit += generalCommit
        totalPurposePaid += purposePaid
        totalGeneralPaid += generalPaid

        if (purposeCategory = "수익자")
        {
            purposeUserCurrent += current
            purposeUserCommit += commit
            purposeUserPaid += paid
        }
        else if (purposeCategory = "국고사업")
        {
            purposeNationalCurrent += current
            purposeNationalCommit += commit
            purposeNationalPaid += paid
        }
        else if (purposeCategory = "목적사업")
        {
            purposeProjectCurrent += current
            purposeProjectCommit += commit
            purposeProjectPaid += paid
        }
        else if (generalCategory = "통합")
        {
            generalIntegratedCurrent += current
            generalIntegratedCommit += commit
            generalIntegratedPaid += paid
        }
        else if (generalCategory = "미래")
        {
            generalFutureCurrent += current
            generalFutureCommit += commit
            generalFuturePaid += paid
        }
        else if (generalCategory = "특성")
        {
            generalSpecialCurrent += current
            generalSpecialCommit += commit
            generalSpecialPaid += paid
        }
        else if (generalCategory = "일반")
        {
            generalPlainCurrent += current
            generalPlainCommit += commit
            generalPlainPaid += paid
        }

        if (commit > current)
            overCount++
    }

    if (!rows.Length())
    {
        errMsg := "실제 산출내역 행을 찾지 못했습니다.`n`n셀병합해제 후 다운로드한 사업관리카드(현액) 파일인지 확인해 주세요."
        return false
    }

    rate := (totalCurrent != 0) ? (totalCommit / totalCurrent * 100) : 0
    paidRate := (totalCurrent != 0) ? (totalPaid / totalCurrent * 100) : 0
    balance := totalCurrent - totalCommit
    paidBalance := totalCurrent - totalPaid
    draftRate := (totalCurrent != 0) ? (totalDraft / totalCurrent * 100) : 0
    draftBalance := totalCurrent - totalDraft
    resourceTotal := totalPurpose + totalGeneral

    if (sourceTotalFound)
    {
        if (Abs(totalCurrent - sourceCurrent) < 0.5
            && Abs(totalDraft - sourceDraft) < 0.5
            && Abs(totalCommit - sourceCommit) < 0.5
            && Abs(totalPaid - sourcePaid) < 0.5)
            verifyText := "원본 총계 일치"
        else
            verifyText := "원본 총계 불일치"
    }
    else
    {
        verifyText := "원본 총계 행 없음"
    }

    if (sourceTotalFound && colSettle && colGeneral)
    {
        if (Abs(totalPurpose - sourcePurpose) < 0.5 && Abs(totalGeneral - sourceGeneral) < 0.5)
            resourceVerifyText := "재원 총계 일치"
        else
            resourceVerifyText := "재원 총계 확인 필요"
    }
    else if (Abs(resourceTotal - totalCurrent) < 0.5)
        resourceVerifyText := "산출내역 재원구분 일치"
    else
        resourceVerifyText := "산출내역 재원구분 확인 필요"

    parsed := {rows:rows
        , rowCount:rows.Length()
        , current:totalCurrent
        , draft:totalDraft
        , commit:totalCommit
        , paid:totalPaid
        , rate:rate
        , paidRate:paidRate
        , balance:balance
        , paidBalance:paidBalance
        , draftRate:draftRate
        , draftBalance:draftBalance
        , overCount:overCount
        , settle:totalPurpose
        , general:totalGeneral
        , settleCommit:totalPurposeCommit
        , generalCommit:totalGeneralCommit
        , settlePaid:totalPurposePaid
        , generalPaid:totalGeneralPaid
        , purposeUserCurrent:purposeUserCurrent
        , purposeUserCommit:purposeUserCommit
        , purposeUserPaid:purposeUserPaid
        , purposeProjectCurrent:purposeProjectCurrent
        , purposeProjectCommit:purposeProjectCommit
        , purposeProjectPaid:purposeProjectPaid
        , purposeNationalCurrent:purposeNationalCurrent
        , purposeNationalCommit:purposeNationalCommit
        , purposeNationalPaid:purposeNationalPaid
        , generalIntegratedCurrent:generalIntegratedCurrent
        , generalIntegratedCommit:generalIntegratedCommit
        , generalIntegratedPaid:generalIntegratedPaid
        , generalFutureCurrent:generalFutureCurrent
        , generalFutureCommit:generalFutureCommit
        , generalFuturePaid:generalFuturePaid
        , generalSpecialCurrent:generalSpecialCurrent
        , generalSpecialCommit:generalSpecialCommit
        , generalSpecialPaid:generalSpecialPaid
        , generalPlainCurrent:generalPlainCurrent
        , generalPlainCommit:generalPlainCommit
        , generalPlainPaid:generalPlainPaid
        , sourceTotalFound:sourceTotalFound
        , sourceCurrent:sourceCurrent
        , sourceDraft:sourceDraft
        , sourceCommit:sourceCommit
        , sourcePaid:sourcePaid
        , sourcePurpose:sourcePurpose
        , sourceGeneral:sourceGeneral
        , verifyText:verifyText
        , resourceVerifyText:resourceVerifyText}

    return true
}

SSOK_Expense_BudgetDashboard_GetResourceType(calc)
{
    ; 기존 호출 호환용: 산출내역만으로 목적/일반을 구분합니다.
    text := calc . ""
    if RegExMatch(text, "[\(（]\s*수\s*[\)）]")
        return "목적재원"
    if RegExMatch(text, "[\(（]\s*목[^\)）]*[\)）]")
        return "목적재원"
    return "일반재원"
}

SSOK_Expense_BudgetDashboard_GetPurposeCategory(business, subItem, calc)
{
    text := calc . ""
    if RegExMatch(text, "[\(（]\s*수\s*[\)）]")
        return "수익자"

    if RegExMatch(text, "[\(（]\s*목[^\)）]*[\)）]")
    {
        if (InStr(business . "", "[국고]") || InStr(subItem . "", "[국고]"))
            return "국고사업"
        return "목적사업"
    }
    return ""
}

SSOK_Expense_BudgetDashboard_GetGeneralCategory(calc)
{
    text := calc . ""
    if RegExMatch(text, "[\(（]\s*통합[^\)）]*(?:[\)）]|$)")
        return "통합"
    if RegExMatch(text, "[\(（]\s*(미래[^\)）]*|미\s*\d*)\s*(?:[\)）]|$)")
        return "미래"
    if RegExMatch(text, "[\(（]\s*특성[^\)）]*[\)）]")
        return "특성"
    return "일반"
}

SSOK_Expense_BudgetDashboard_GetGeneralGroupName(calc, category)
{
    text := calc . ""
    if (category = "통합")
    {
        if RegExMatch(text, "[\(（]\s*(통합[^\)）]*)(?:[\)）]|$)", m)
            return "(" . Trim(m1) . ")"
    }
    else if (category = "미래")
    {
        if RegExMatch(text, "[\(（]\s*(미래[^\)）]*|미\s*\d*)\s*(?:[\)）]|$)", m)
            return "(" . Trim(m1) . ")"
    }
    else if (category = "특성")
    {
        if RegExMatch(text, "[\(（]\s*(특성[^\)）]*)[\)）]", m)
            return "(" . Trim(m1) . ")"
    }
    return "일반"
}

SSOK_Expense_BudgetDashboard_GetIntegratedName(calc)
{
    text := calc . ""
    if RegExMatch(text, "[\(（]\s*(통합[^\)）]*)(?:[\)）]|$)", m)
    {
        name := Trim(m1)
        if (name != "")
            return "(" . name . ")"
    }
    return ""
}

SSOK_Expense_BudgetDashboard_GetCellText(ws, r, c)
{
    if (!c)
        return ""

    value := ""
    try value := ws.Cells.Item(r, c).Value2
    catch
        return ""

    if IsObject(value)
        return ""

    value := value . ""
    value := StrReplace(value, "`r", " ")
    value := StrReplace(value, "`n", " ")
    value := StrReplace(value, "`t", " ")
    return Trim(value)
}

SSOK_Expense_BudgetDashboard_HeaderKey(text)
{
    s := text . ""
    s := StrReplace(s, Chr(160), "")
    s := StrReplace(s, "　", "")
    s := Trim(s)
    s := RegExReplace(s, "[\s\[\]\(\)（）{}<>._:/\\\-]+")
    return s
}

SSOK_Expense_BudgetDashboard_ParseNumber(value)
{
    s := Trim(value . "")
    if (s = "" || s = "-")
        return 0

    negative := false
    if (SubStr(s, 1, 1) = "(" && SubStr(s, 0) = ")")
    {
        negative := true
        s := SubStr(s, 2, StrLen(s) - 2)
    }

    s := StrReplace(s, ",", "")
    s := StrReplace(s, "%", "")
    s := StrReplace(s, "원", "")
    s := RegExReplace(s, "[^0-9.\-]")

    if (s = "" || s = "-" || s = ".")
        return 0

    n := s + 0
    if (negative && n > 0)
        n := -n
    return n
}

SSOKBudgetDashboardGuiSize:
    if (A_EventInfo != 1)
        SSOK_Expense_BudgetDashboard_Scroll()
return

SSOK_Expense_BudgetDashboard_Scroll(axis := -1, target := 0)
{
    global SSOK_BudgetDashboardViewport, SSOK_BudgetDashboardHwnd
    view := SSOK_BudgetDashboardViewport
    if (!IsObject(view) || view.hwnd != SSOK_BudgetDashboardHwnd)
        return
    hwnd := view.hwnd
    VarSetCapacity(rect, 16, 0)
    DllCall("GetClientRect", "Ptr", hwnd, "Ptr", &rect)
    scale := A_ScreenDPI / 96
    width := Round(1498 * scale)
    height := Round(990 * scale)
    pageX := NumGet(rect, 8, "Int")
    pageY := NumGet(rect, 12, "Int")
    x := Max(0, Min(axis = 0 ? target : view.x, width - pageX))
    y := Max(0, Min(axis = 1 ? target : view.y, height - pageY))
    dx := view.x - x
    dy := view.y - y
    view.x := x
    view.y := y
    if (dx || dy)
    {
        ; Tab3 has its own child window. Move only direct children of the dashboard.
        child := DllCall("GetWindow", "Ptr", hwnd, "UInt", 5, "Ptr")
        while (child)
        {
            DllCall("GetWindowRect", "Ptr", child, "Ptr", &rect)
            DllCall("MapWindowPoints", "Ptr", 0, "Ptr", hwnd, "Ptr", &rect, "UInt", 1)
            DllCall("SetWindowPos", "Ptr", child, "Ptr", 0
                , "Int", NumGet(rect, 0, "Int") + dx, "Int", NumGet(rect, 4, "Int") + dy
                , "Int", 0, "Int", 0, "UInt", 0x1D)
            child := DllCall("GetWindow", "Ptr", child, "UInt", 2, "Ptr")
        }
        DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x85)
    }
    VarSetCapacity(info, 28, 0)
    NumPut(28, info, 0, "UInt")
    NumPut(7, info, 4, "UInt")
    Loop, 2
    {
        bar := A_Index - 1
        NumPut((bar ? height : width) - 1, info, 12, "Int")
        NumPut(bar ? pageY : pageX, info, 16, "UInt")
        NumPut(bar ? y : x, info, 20, "Int")
        DllCall("SetScrollInfo", "Ptr", hwnd, "Int", bar, "Ptr", &info, "Int", 1)
    }
}

SSOK_Expense_BudgetDashboard_ScrollBar(wParam, lParam, msg, hwnd)
{
    global SSOK_BudgetDashboardViewport, SSOK_BudgetDashboardHwnd
    view := SSOK_BudgetDashboardViewport
    if (lParam || !IsObject(view) || hwnd != view.hwnd || hwnd != SSOK_BudgetDashboardHwnd)
        return
    axis := msg = 0x115
    action := wParam & 0xFFFF
    VarSetCapacity(info, 28, 0)
    NumPut(28, info, 0, "UInt")
    NumPut(0x12, info, 4, "UInt")
    DllCall("GetScrollInfo", "Ptr", hwnd, "Int", axis, "Ptr", &info)
    line := Round(32 * A_ScreenDPI / 96)
    page := Max(line, NumGet(info, 16, "UInt") - line)
    if (action = 4 || action = 5)
        target := NumGet(info, 24, "Int")
    else if (action = 6 || action = 7)
        target := action = 6 ? 0 : 0x7FFFFFFF
    else if (action <= 3)
        target := (axis ? view.y : view.x) + (action < 2 ? line : page) * (Mod(action, 2) ? 1 : -1)
    else
        return
    SSOK_Expense_BudgetDashboard_Scroll(axis, target)
    return 0
}

SSOK_Expense_BudgetDashboard_ScrollWheel(wParam, lParam, msg, hwnd)
{
    global SSOK_BudgetDashboardViewport, SSOK_BudgetDashboardHwnd
    view := SSOK_BudgetDashboardViewport
    if (!IsObject(view) || view.hwnd != SSOK_BudgetDashboardHwnd
        || (hwnd != view.hwnd && !DllCall("IsChild", "Ptr", view.hwnd, "Ptr", hwnd)))
        return
    control := hwnd
    while (control && control != view.hwnd)
    {
        WinGetClass, cls, ahk_id %control%
        if (cls = "SysListView32" || cls = "ComboBox")
            return
        control := DllCall("GetParent", "Ptr", control, "Ptr")
    }
    VarSetCapacity(rect, 16, 0)
    DllCall("GetClientRect", "Ptr", view.hwnd, "Ptr", &rect)
    if (NumGet(rect, 12, "Int") >= Round(990 * A_ScreenDPI / 96))
        return
    delta := (wParam >> 16) & 0xFFFF
    if (delta >= 0x8000)
        delta -= 0x10000
    SSOK_Expense_BudgetDashboard_Scroll(1, view.y - Round(delta * 0.8 * A_ScreenDPI / 96))
    return 0
}

SSOK_Expense_BudgetDashboard_ShowDashboard()
{
    global SSOK_BudgetDashboardViewport
    global SSOK_BudgetDashboardPurposeAllLabel, SSOK_BudgetDashboardPurposeAllView, SSOK_BudgetDashboardPurposeAllSort, SSOK_BudgetDashboardPurposeAllLV, SSOK_BudgetDashboardPurposeAllStatus, SSOK_BudgetDashboardPurposeAllExport, SSOK_BudgetDashboardGeneralAllLabel, SSOK_BudgetDashboardGeneralAllView, SSOK_BudgetDashboardGeneralAllSort, SSOK_BudgetDashboardGeneralAllLV, SSOK_BudgetDashboardGeneralAllStatus, SSOK_BudgetDashboardGeneralAllExport, SSOK_BudgetDashboardWorkAllLV, SSOK_BudgetDashboardWorkAllStatus, SSOK_BudgetDashboardWorkAllExport, SSOK_BudgetDashboardPurposeTotal, SSOK_BudgetDashboardGeneralTotal, SSOK_BudgetDashboardWorkTotal
    global SSOK_BudgetDashboardPurposeProjectExport, SSOK_BudgetDashboardPurposeProjectLabel, SSOK_BudgetDashboardPurposeNationalExport, SSOK_BudgetDashboardPurposeNationalLabel, SSOK_BudgetDashboardPurposeUserExport, SSOK_BudgetDashboardPurposeUserLabel, SSOK_BudgetDashboardFutureExport, SSOK_BudgetDashboardFutureLabel, SSOK_BudgetDashboardSpecialExport, SSOK_BudgetDashboardSpecialLabel, SSOK_BudgetDashboardIntegratedExport, SSOK_BudgetDashboardIntegratedLabel, SSOK_BudgetDashboardGeneralExport, SSOK_BudgetDashboardGeneralLabel, SSOK_BudgetDashboardWorkGeneralExport, SSOK_BudgetDashboardWorkPurposeExport
    global SSOK_BudgetDashboardFileDrop, SSOK_BudgetDashboardPendingLV, SSOK_BudgetDashboardUnusedLV
    global SSOK_BudgetDashboardPendingView, SSOK_BudgetDashboardOverView, SSOK_BudgetDashboardUnusedView
    global SSOK_BudgetDashboardOverLV, SSOK_BudgetDashboardOverStatus
    global SSOK_BudgetDashboardSubtotal, SSOK_BudgetDashboardCostLV, SSOK_BudgetDashboardCostStatus
    global SSOK_BudgetDashboardCostResource, SSOK_BudgetDashboardCostSort
    global SSOK_BudgetDashboardPurposeProjectSort, SSOK_BudgetDashboardPurposeNationalSort, SSOK_BudgetDashboardPurposeUserSort, SSOK_BudgetDashboardFutureSort, SSOK_BudgetDashboardSpecialSort, SSOK_BudgetDashboardIntegratedSort, SSOK_BudgetDashboardGeneralSort
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardHwnd, SSOK_BudgetDashboardFilePath
    global SSOK_BudgetDashboardViewChoice, SSOK_BudgetDashboardSearch, SSOK_BudgetDashboardManagerSearch
    global SSOK_BudgetDashboardSortChoice, SSOK_BudgetDashboardResourceChoice
    global SSOK_BudgetDashboardHideZero, SSOK_BudgetDashboardOverOnly
    global SSOK_BudgetDashboardListStatus
    global SSOK_BudgetDashboardTab, SSOK_BudgetDashboardMainLV
    global SSOK_BudgetDashboardPurposeSubTab
    global SSOK_BudgetDashboardPurposeUserLV, SSOK_BudgetDashboardPurposeUserStatus, SSOK_BudgetDashboardPurposeUserView
    global SSOK_BudgetDashboardPurposeProjectLV, SSOK_BudgetDashboardPurposeProjectStatus, SSOK_BudgetDashboardPurposeProjectView
    global SSOK_BudgetDashboardPurposeNationalLV, SSOK_BudgetDashboardPurposeNationalStatus, SSOK_BudgetDashboardPurposeNationalView
    global SSOK_BudgetDashboardGeneralSubTab
    global SSOK_BudgetDashboardFutureLV, SSOK_BudgetDashboardFutureStatus, SSOK_BudgetDashboardFutureView
    global SSOK_BudgetDashboardSpecialLV, SSOK_BudgetDashboardSpecialStatus, SSOK_BudgetDashboardSpecialView
    global SSOK_BudgetDashboardIntegratedLV, SSOK_BudgetDashboardIntegratedStatus, SSOK_BudgetDashboardIntegratedView
    global SSOK_BudgetDashboardGeneralLV, SSOK_BudgetDashboardGeneralStatus, SSOK_BudgetDashboardGeneralView
    global SSOK_BudgetDashboardWorkSubTab
    global SSOK_BudgetDashboardWorkGeneralLV, SSOK_BudgetDashboardWorkGeneralStatus
    global SSOK_BudgetDashboardWorkPurposeLV, SSOK_BudgetDashboardWorkPurposeStatus

    if !IsObject(SSOK_BudgetDashboardParsed)
    {
        SSOK_Expense_BudgetDashboard_Show()
        return
    }

    Gui, SSOKBudgetDashboard:Destroy
    global SSOK_BudgetDashboardSummaryControls
    SSOK_BudgetDashboardSummaryControls := {}
    global SSOK_BudgetDashboardHeaders
    SSOK_BudgetDashboardHeaders := {}
    global SSOK_BudgetDashboardRowColors
    SSOK_BudgetDashboardRowColors := {}
    global SSOK_BudgetDashboardFonts, SSOK_BudgetDashboardButtons, SSOK_BudgetDashboardButtonGroups, SSOK_BudgetDashboardHeaderSort
    for _, font in SSOK_BudgetDashboardFonts
        DllCall("DeleteObject", "Ptr", font)
    SSOK_BudgetDashboardFonts := {}
    SSOK_BudgetDashboardButtons := {}
    SSOK_BudgetDashboardButtonGroups := {}
    SSOK_BudgetDashboardHeaderSort := {}
    OnMessage(0x4E, Func("SSOK_Expense_BudgetDashboard_CustomDraw"))
    p := SSOK_BudgetDashboardParsed
    dashboardTitle := SSOK_Expense_BudgetDashboard_Title()
    SSOK_BudgetDashboardViewChoice := "세부항목별"
    SSOK_BudgetDashboardSearch := ""
    SSOK_BudgetDashboardManagerSearch := ""
    global SSOK_BudgetDashboardKpiControls, SSOK_BudgetDashboardScopeStatus
    SSOK_BudgetDashboardKpiControls := {}
    SSOK_BudgetDashboardSortChoice := "현액 큰순"
    SSOK_BudgetDashboardResourceChoice := "전체"
    SSOK_BudgetDashboardSubtotal := 0
    SSOK_BudgetDashboardHideZero := 0
    SSOK_BudgetDashboardOverOnly := 0
    global SSOK_BudgetDashboardLastSearch, SSOK_BudgetDashboardLastOver
    SSOK_BudgetDashboardLastSearch := Chr(30)
    SSOK_BudgetDashboardLastOver := 0
    SSOK_BudgetDashboardPurposeProjectView := "세부내역별"
    SSOK_BudgetDashboardPurposeNationalView := "세부내역별"
    SSOK_BudgetDashboardPurposeUserView := "세부내역별"
    SSOK_BudgetDashboardFutureView := "세부내역별"
    SSOK_BudgetDashboardSpecialView := "세부내역별"
    SSOK_BudgetDashboardIntegratedView := "세부내역별"
    SSOK_BudgetDashboardGeneralView := "세부내역별"

    SplitPath, SSOK_BudgetDashboardFilePath, sourceName

    Gui, SSOKBudgetDashboard:Destroy
    Gui, SSOKBudgetDashboard:New, -ToolWindow +MinimizeBox +Resize +MinSize420x300 +0x300000 +HwndSSOK_BudgetDashboardHwnd, 예산 DashBoard
    SSOK_Expense_BudgetDashboard_SetIcon(SSOK_BudgetDashboardHwnd)
    Gui, SSOKBudgetDashboard:Margin, 18, 12
    Gui, SSOKBudgetDashboard:Color, F7FBFF

    Gui, SSOKBudgetDashboard:Font, s13 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x18 y10 w710 h28 c005BAC, %dashboardTitle%
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x18 y32 w900 h18 c555555 vSSOK_BudgetDashboardScopeStatus, % "산출내역 " . p.rowCount . "행  |  초과집행 " . p.overCount . "건  |  " . p.verifyText . "  |  " . p.resourceVerifyText
    Gui, SSOKBudgetDashboard:Add, Text, x940 y32 w540 h18 Right c777777, %sourceName%

    balanceColor := (p.balance < 0) ? "C62828" : "555555"
    paidBalanceColor := (p.paidBalance < 0) ? "C62828" : "555555"

    ; 각 박스: 전체값 + 일반재원/목적재원 값을 같은 틀 안에 표시
    SSOK_Expense_BudgetDashboard_AddSplitKpi(18, 50, 237, "예산현액"
        , SSOK_Expense_FormatNumber(p.current) . "원"
        , "일반 " . SSOK_Expense_FormatNumber(p.general) . "원"
        , "목적 " . SSOK_Expense_FormatNumber(p.settle) . "원", "005BAC")
    SSOK_Expense_BudgetDashboard_AddSplitKpi(263, 50, 237, "계약금액 (원인행위)"
        , SSOK_Expense_FormatNumber(p.commit) . "원"
        , "일반 " . SSOK_Expense_FormatNumber(p.generalCommit) . "원"
        , "목적 " . SSOK_Expense_FormatNumber(p.settleCommit) . "원", "6A5ACD")
    SSOK_Expense_BudgetDashboard_AddSplitKpi(508, 50, 237, "지급액"
        , SSOK_Expense_FormatNumber(p.paid) . "원"
        , "일반 " . SSOK_Expense_FormatNumber(p.generalPaid) . "원"
        , "목적 " . SSOK_Expense_FormatNumber(p.settlePaid) . "원", "3A6EA5")
    SSOK_Expense_BudgetDashboard_AddSplitKpi(753, 50, 237, "미지출액 (지급대기)"
        , SSOK_Expense_FormatNumber(p.commit - p.paid) . "원"
        , "일반 " . SSOK_Expense_FormatNumber(p.generalCommit - p.generalPaid) . "원"
        , "목적 " . SSOK_Expense_FormatNumber(p.settleCommit - p.settlePaid) . "원", "3A6EA5")
    SSOK_Expense_BudgetDashboard_AddSplitKpi(998, 50, 237, "예산잔액 (불용예산액)"
        , SSOK_Expense_FormatNumber(p.current - p.commit) . "원"
        , "일반 " . SSOK_Expense_FormatNumber(p.general - p.generalCommit) . "원"
        , "목적 " . SSOK_Expense_FormatNumber(p.settle - p.settleCommit) . "원", "555555")
    SSOK_Expense_BudgetDashboard_AddSplitKpi(1243, 50, 237, "집행률 (원인행위)"
        , SSOK_Expense_BudgetDashboard_FormatRate(p.current, p.commit)
        , "일반 " . SSOK_Expense_BudgetDashboard_FormatRate(p.general, p.generalCommit)
        , "목적 " . SSOK_Expense_BudgetDashboard_FormatRate(p.settle, p.settleCommit), "00856A")

    Gui, SSOKBudgetDashboard:Font, s9 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Font, s9 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x18 y928 w1462 h44 +Border Center 0x200 vSSOK_BudgetDashboardFileDrop gSSOK_Expense_BudgetDashboard_PickFile c005BAC, 사업관리카드(현액) 또는 집행실적 xls / xlsx 파일을 여기에 붙여 놓아주세요 (클릭하여 선택)
    Gui, SSOKBudgetDashboard:Add, Tab3, x18 y174 w1462 h748 vSSOK_BudgetDashboardTab gSSOK_Expense_BudgetDashboard_SelectSection, 전체 현황|목적재원 관리|일반재원 관리|업무추진비 관리|미지출액 관리|초과집행 관리|불용액 관리|원가통계비목별 합계

    ; 전체 현황
    Gui, SSOKBudgetDashboard:Tab, 1, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x68 y175 w180 vSSOK_BudgetDashboardViewChoice gSSOK_Expense_BudgetDashboard_Refresh, 세부사업별|세부항목별||산출내역별|원가통계비목별|세부항목담당자별|재원별|재원구분별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardViewChoice", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|산출내역별|원가통계비목별", 32, 212, 116, "view")
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x594 y175 w190 vSSOK_BudgetDashboardSortChoice gSSOK_Expense_BudgetDashboard_Refresh, 현액 큰순||품의액 큰순|원인행위 큰순|집행률 높은순|집행률 낮은순|목적재원 큰순|목적 집행률 높은순|일반재원 큰순|일반 집행률 높은순|이름순
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x832 y175 w105 vSSOK_BudgetDashboardResourceChoice gSSOK_Expense_BudgetDashboard_Refresh, 전체||목적재원|일반재원
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardResourceChoice", "전체|일반재원|목적재원", "전체|일반재원|목적재원", 530, 212, 50, "resource")
    Gui, SSOKBudgetDashboard:Add, CheckBox, x310 y246 w100 h24 vSSOK_BudgetDashboardHideZero gSSOK_Expense_BudgetDashboard_Refresh, 0원 행 제외
    Gui, SSOKBudgetDashboard:Add, CheckBox, x430 y246 w105 h24 vSSOK_BudgetDashboardOverOnly gSSOK_Expense_BudgetDashboard_Refresh, 초과집행만
    Gui, SSOKBudgetDashboard:Add, Button, x1248 y208 w86 h30 gSSOK_Expense_BudgetDashboard_ExportOverall, Excel 추출
    Gui, SSOKBudgetDashboard:Add, Button, x1340 y208 w126 h30 gSSOK_Expense_BudgetDashboard_ExportExe, 배포용 EXE 만들기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, CheckBox, x32 y246 w260 h24 vSSOK_BudgetDashboardSubtotal gSSOK_Expense_BudgetDashboard_Refresh, 재원구분별 합계보기
    Gui, SSOKBudgetDashboard:Add, ListView, x32 y304 w1434 h528 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardMainLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|목적재원|일반재원|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardMainLV", [120,120,165,100,100,100,100,105,110,85,85,85,140], 32, 276, 1434, 556)
    Gui, SSOKBudgetDashboard:Add, Text, x32 y838 w1434 h34 +0x200 vSSOK_BudgetDashboardListStatus Hidden c555555,

    ; 목적재원: 목적사업 / 국고보조금 / 수익자
    Gui, SSOKBudgetDashboard:Tab, 2, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x46 y214 w260 vSSOK_BudgetDashboardPurposeSubTab gSSOK_Expense_BudgetDashboard_SelectSection, 전체||목적사업|국고보조금|수익자
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardPurposeSubTab", "전체|목적사업비|국고보조금|수익자부담금", "전체|목적사업|국고보조금|수익자", 46, 212, 100, "section")
    Gui, SSOKBudgetDashboard:Add, Text, x560 y214 w890 h28 +0x200 c005BAC vSSOK_BudgetDashboardPurposeTotal,

    ; 목적재원 > 목적사업
    Gui, SSOKBudgetDashboard:Tab, 2, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardPurposeAllLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardPurposeAllView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardPurposeAllView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardPurposeAllSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardPurposeAllLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardPurposeAllLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardPurposeAllStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardPurposeAllExport gSSOK_Expense_BudgetDashboard_ExportPurposeAll, 이 탭 Excel 추출

    ; 목적재원 > 국고보조금
    Gui, SSOKBudgetDashboard:Tab, 2, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardPurposeProjectLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardPurposeProjectView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardPurposeProjectView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardPurposeProjectSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardPurposeProjectLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardPurposeProjectLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardPurposeProjectStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardPurposeProjectExport gSSOK_Expense_BudgetDashboard_ExportPurposeProject, 이 탭 Excel 추출

    ; 목적재원 > 국고보조금
    Gui, SSOKBudgetDashboard:Tab, 2, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardPurposeNationalLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardPurposeNationalView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardPurposeNationalView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardPurposeNationalSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardPurposeNationalLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardPurposeNationalLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardPurposeNationalStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardPurposeNationalExport gSSOK_Expense_BudgetDashboard_ExportPurposeNational, 이 탭 Excel 추출

    ; 목적재원 > 수익자
    Gui, SSOKBudgetDashboard:Tab, 2, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardPurposeUserLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardPurposeUserView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardPurposeUserView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardPurposeUserSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardPurposeUserLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardPurposeUserLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardPurposeUserStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardPurposeUserExport gSSOK_Expense_BudgetDashboard_ExportPurposeUser, 이 탭 Excel 추출

    ; 일반재원: 미래 / 특성 / 통합 / 일반
    Gui, SSOKBudgetDashboard:Tab, 3, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x46 y214 w260 vSSOK_BudgetDashboardGeneralSubTab gSSOK_Expense_BudgetDashboard_SelectSection, 전체||미래|특성|통합|일반
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardGeneralSubTab", "전체|미래학교|특성경비|통합교부|자체예산", "전체|미래|특성|통합|일반", 46, 212, 100, "section")
    Gui, SSOKBudgetDashboard:Add, Text, x560 y214 w890 h28 +0x200 c005BAC vSSOK_BudgetDashboardGeneralTotal,

    ; 일반재원 > 미래
    Gui, SSOKBudgetDashboard:Tab, 3, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardGeneralAllLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardGeneralAllView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardGeneralAllView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardGeneralAllSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardGeneralAllLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardGeneralAllLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardGeneralAllStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardGeneralAllExport gSSOK_Expense_BudgetDashboard_ExportGeneralAll, 이 탭 Excel 추출

    ; 일반재원 > 특성
    Gui, SSOKBudgetDashboard:Tab, 3, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardFutureLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardFutureView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardFutureView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardFutureSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardFutureLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardFutureLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardFutureStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardFutureExport gSSOK_Expense_BudgetDashboard_ExportGeneralFuture, 이 탭 Excel 추출

    ; 일반재원 > 특성
    Gui, SSOKBudgetDashboard:Tab, 3, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardSpecialLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardSpecialView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardSpecialView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardSpecialSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardSpecialLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardSpecialLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardSpecialStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardSpecialExport gSSOK_Expense_BudgetDashboard_ExportGeneralSpecial, 이 탭 Excel 추출

    ; 일반재원 > 통합
    Gui, SSOKBudgetDashboard:Tab, 3, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardIntegratedLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardIntegratedView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardIntegratedView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardIntegratedSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardIntegratedLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardIntegratedLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardIntegratedStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardIntegratedExport gSSOK_Expense_BudgetDashboard_ExportGeneralIntegrated, 이 탭 Excel 추출

    ; 일반재원 > 일반
    Gui, SSOKBudgetDashboard:Tab, 3, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x46 y252 w36 h24 +0x200 vSSOK_BudgetDashboardGeneralLabel, 보기
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x84 y250 w140 vSSOK_BudgetDashboardGeneralView gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 세부사업별|세부항목별|세부내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardGeneralView", "세부사업별|세부항목별|세부내역별|원가통계비목별", "세부사업별|세부항목별|세부내역별|원가통계비목별", 84, 248, 116, "view")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x560 y250 w190 vSSOK_BudgetDashboardGeneralSort gSSOK_Expense_BudgetDashboard_ResourceViewRefresh, 이름순||현액 큰순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y312 w1406 h489 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardGeneralLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardGeneralLV", [130,130,200,115,100,105,100,105,110,100,170], 46, 284, 1406, 517)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y810 w1190 h58 +0x200 vSSOK_BudgetDashboardGeneralStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y823 w168 h34 vSSOK_BudgetDashboardGeneralExport gSSOK_Expense_BudgetDashboard_ExportGeneralPlain, 이 탭 Excel 추출

    ; 업무추진비: 일반 / 목적
    Gui, SSOKBudgetDashboard:Tab, 4, 1
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x46 y214 w260 vSSOK_BudgetDashboardWorkSubTab gSSOK_Expense_BudgetDashboard_SelectSection, 전체||일반|목적
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardWorkSubTab", "전체|일반|목적", "전체|일반|목적", 46, 212, 100, "section")
    Gui, SSOKBudgetDashboard:Add, Text, x560 y214 w890 h28 +0x200 c005BAC vSSOK_BudgetDashboardWorkTotal,

    Gui, SSOKBudgetDashboard:Tab, 4, 1
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y282 w1406 h529 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardWorkAllLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardWorkAllLV", [160,160,235,130,95,95,105,95,95,95,95,170], 46, 254, 1406, 557)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y818 w1190 h54 +0x200 vSSOK_BudgetDashboardWorkAllStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y829 w168 h34 vSSOK_BudgetDashboardWorkAllExport gSSOK_Expense_BudgetDashboard_ExportWorkAll, 이 탭 Excel 추출

    Gui, SSOKBudgetDashboard:Tab, 4, 1
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y282 w1406 h529 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardWorkGeneralLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardWorkGeneralLV", [160,160,235,130,95,95,105,95,95,95,95,170], 46, 254, 1406, 557)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y818 w1190 h54 +0x200 vSSOK_BudgetDashboardWorkGeneralStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y829 w168 h34 vSSOK_BudgetDashboardWorkGeneralExport gSSOK_Expense_BudgetDashboard_ExportWorkGeneral, 이 탭 Excel 추출

    Gui, SSOKBudgetDashboard:Tab, 4, 1
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, ListView, x46 y282 w1406 h529 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardWorkPurposeLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardWorkPurposeLV", [160,160,235,130,95,95,105,95,95,95,95,170], 46, 254, 1406, 557)
    Gui, SSOKBudgetDashboard:Add, Text, x46 y818 w1190 h54 +0x200 vSSOK_BudgetDashboardWorkPurposeStatus Hidden c555555,
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y829 w168 h34 vSSOK_BudgetDashboardWorkPurposeExport gSSOK_Expense_BudgetDashboard_ExportWorkPurpose, 이 탭 Excel 추출

    Gui, SSOKBudgetDashboard:Tab, 6, 1
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x32 y212 w180 vSSOK_BudgetDashboardOverView gSSOK_Expense_BudgetDashboard_OverViewRefresh, 세부사업별|세부항목별|산출내역별||원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardOverView", "세부사업별|세부항목별|산출내역별|원가통계비목별", "세부사업별|세부항목별|산출내역별|원가통계비목별", 32, 212, 116, "balanceView")
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x540 y214 w700 h26, 초과집행 산출내역과 같은 세부사업·세부항목·원가통계비목의 전체 내역을 함께 표시합니다.
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y210 w168 h30 gSSOK_Expense_BudgetDashboard_ExportOver, 이 탭 Excel 추출
    Gui, SSOKBudgetDashboard:Add, ListView, x32 y278 w1434 h554 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardOverLV, 상태|재원|세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardOverLV", [65,75,120,140,210,110,100,110,100,110,120,105], 32, 250, 1434, 582)
    Gui, SSOKBudgetDashboard:Add, Text, x32 y838 w1434 h54 vSSOK_BudgetDashboardOverStatus Hidden,

    Gui, SSOKBudgetDashboard:Tab, 5, 1
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x32 y212 w180 vSSOK_BudgetDashboardPendingView gSSOK_Expense_BudgetDashboard_PendingViewRefresh, 세부사업별||세부항목별|산출내역별|원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardPendingView", "세부사업별|세부항목별|산출내역별|원가통계비목별", "세부사업별|세부항목별|산출내역별|원가통계비목별", 32, 212, 116, "balanceView")
    Gui, SSOKBudgetDashboard:Add, Text, x540 y214 w700 h26, 계약금액 - 지급액이 0보다 큰 지급대기 내역입니다.
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y210 w168 h30 gSSOK_Expense_BudgetDashboard_ExportPending, 이 탭 Excel 추출
    Gui, SSOKBudgetDashboard:Add, ListView, x32 y278 w1434 h554 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardPendingLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardPendingLV", [130,130,200,115,100,105,100,105,110,100,170], 32, 250, 1434, 582)

    Gui, SSOKBudgetDashboard:Tab, 7, 1
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x32 y212 w180 vSSOK_BudgetDashboardUnusedView gSSOK_Expense_BudgetDashboard_UnusedViewRefresh, 세부사업별||세부항목별|산출내역별|원가통계비목별
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardUnusedView", "세부사업별|세부항목별|산출내역별|원가통계비목별", "세부사업별|세부항목별|산출내역별|원가통계비목별", 32, 212, 116, "balanceView")
    Gui, SSOKBudgetDashboard:Add, Text, x540 y214 w700 h26, 예산현액 - 계약금액이 0보다 큰 내역입니다. 현재 미계약 잔액이며 확정 불용액은 아닙니다.
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y210 w168 h30 gSSOK_Expense_BudgetDashboard_ExportUnused, 이 탭 Excel 추출
    Gui, SSOKBudgetDashboard:Add, ListView, x32 y278 w1434 h554 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardUnusedLV, 세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardUnusedLV", [130,130,200,115,100,105,100,105,110,100,170], 32, 250, 1434, 582)

    Gui, SSOKBudgetDashboard:Tab, 8, 1
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x32 y213 w140 vSSOK_BudgetDashboardCostResource gSSOK_Expense_BudgetDashboard_CostRefresh, 전체||일반재원|목적재원
    SSOK_Expense_BudgetDashboard_AddChoiceButtons("SSOK_BudgetDashboardCostResource", "전체|일반재원|목적재원", "전체|일반재원|목적재원", 32, 211, 85, "resource")
    Gui, SSOKBudgetDashboard:Add, DropDownList, Hidden x305 y213 w180 vSSOK_BudgetDashboardCostSort gSSOK_Expense_BudgetDashboard_CostRefresh, 현액 큰순||이름순|원인행위 큰순|지급액 큰순|잔액 큰순|집행률 높은순|집행률 낮은순
    Gui, SSOKBudgetDashboard:Add, Text, x500 y215 w620 h24, 인건비 및 법정부담금은 인건비로 통합합니다.
    Gui, SSOKBudgetDashboard:Add, Button, x1270 y210 w168 h30 gSSOK_Expense_BudgetDashboard_ExportCost, 이 탭 Excel 추출
    Gui, SSOKBudgetDashboard:Add, ListView, x32 y278 w1434 h554 Grid -Multi NoSort gSSOK_Expense_BudgetDashboard_HeaderClick vSSOK_BudgetDashboardCostLV, 원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|목적재원|일반재원
    SSOK_Expense_BudgetDashboard_AddTopSummary("SSOK_BudgetDashboardCostLV", [300,120,120,120,120,130,120,120,120], 32, 250, 1434, 582)
    Gui, SSOKBudgetDashboard:Add, Text, x32 y838 w1434 h54 vSSOK_BudgetDashboardCostStatus Hidden,

    Gui, SSOKBudgetDashboard:Tab
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x740 y176 w80 h24 +0x200, 사업명 검색:
    Gui, SSOKBudgetDashboard:Add, Edit, x824 y174 w220 h24 vSSOK_BudgetDashboardSearch gSSOK_Expense_BudgetDashboard_Refresh
    Gui, SSOKBudgetDashboard:Add, Text, x1060 y176 w124 h24 +0x200, 사업담당자명 검색:
    Gui, SSOKBudgetDashboard:Add, Edit, x1186 y174 w280 h24 vSSOK_BudgetDashboardManagerSearch gSSOK_Expense_BudgetDashboard_Refresh
    Gui, SSOKBudgetDashboard:Default
    SSOK_Expense_BudgetDashboard_RefreshAll()
    SSOK_BudgetDashboardViewport := {hwnd:SSOK_BudgetDashboardHwnd, x:0, y:0}
    OnMessage(0x114, "SSOK_Expense_BudgetDashboard_ScrollBar")
    OnMessage(0x115, "SSOK_Expense_BudgetDashboard_ScrollBar")
    OnMessage(0x20A, "SSOK_Expense_BudgetDashboard_ScrollWheel")
    Gui, SSOKBudgetDashboard:Show, Hide w1498 h990 Center
    WinGetPos,,, outerW, outerH, ahk_id %SSOK_BudgetDashboardHwnd%
    SysGet, area, MonitorWorkArea
    scale := A_ScreenDPI / 96
    width := Max(100, 1498 - Ceil(Max(0, outerW - (areaRight - areaLeft)) / scale))
    height := Max(100, 990 - Ceil(Max(0, outerH - (areaBottom - areaTop)) / scale))
    Gui, SSOKBudgetDashboard:Show, w%width% h%height% Center, %dashboardTitle%
    SSOK_Expense_BudgetDashboard_Scroll()
    ; Refresh again after the opening GUI event and native paint callbacks finish.
    SetTimer, SSOK_Expense_BudgetDashboard_RefreshDeferred, -180
}


SSOK_Expense_BudgetDashboard_FilterRows()
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardSearch, SSOK_BudgetDashboardManagerSearch
    businessQuery := Trim(SSOK_BudgetDashboardSearch)
    managerQuery := Trim(SSOK_BudgetDashboardManagerSearch)
    rows := []
    for _, row in SSOK_BudgetDashboardParsed.rows
    {
        ; The business field also accepts a manager's name; the manager field is specific.
        pool := row.business . " " . row.subItem . " " . row.calc . " " . row.manager . " " . row.cost
        if (businessQuery != "" && !InStr(pool, businessQuery))
            continue
        if (managerQuery != "" && !InStr(row.manager, managerQuery))
            continue
        rows.Push(row)
    }
    return rows
}

SSOK_Expense_BudgetDashboard_FilterTotals()
{
    totals := {current:0, commit:0, paid:0, general:0, settle:0, generalCommit:0, settleCommit:0, generalPaid:0, settlePaid:0, rowCount:0, overCount:0}
    for _, row in SSOK_Expense_BudgetDashboard_FilterRows()
    {
        for _, field in ["current", "commit", "paid", "general", "settle", "generalCommit", "settleCommit", "generalPaid", "settlePaid"]
            totals[field] += row[field]
        totals.rowCount++
        if (row.commit > row.current)
            totals.overCount++
    }
    return totals
}

SSOK_Expense_BudgetDashboard_RefreshAll()
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardSearch, SSOK_BudgetDashboardManagerSearch
    if !IsObject(SSOK_BudgetDashboardParsed)
        return
    Gui, SSOKBudgetDashboard:Submit, NoHide
    global SSOK_BudgetDashboardLastSearch, SSOK_BudgetDashboardLastOver, SSOK_BudgetDashboardOverOnly, SSOK_BudgetDashboardSubtotal
    searchKey := Trim(SSOK_BudgetDashboardSearch) . Chr(30) . Trim(SSOK_BudgetDashboardManagerSearch)
    if (searchKey != SSOK_BudgetDashboardLastSearch || SSOK_BudgetDashboardOverOnly != SSOK_BudgetDashboardLastOver)
    {
        detail := searchKey != Chr(30) || SSOK_BudgetDashboardOverOnly
        GuiControl, SSOKBudgetDashboard:ChooseString, SSOK_BudgetDashboardViewChoice, % detail ? "산출내역별" : "세부항목별"
        if (detail)
        {
            SSOK_BudgetDashboardSubtotal := 0
            GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardSubtotal, 0
        }
        SSOK_Expense_BudgetDashboard_MarkChoice("SSOK_BudgetDashboardViewChoice")
        SSOK_BudgetDashboardLastSearch := searchKey
        SSOK_BudgetDashboardLastOver := SSOK_BudgetDashboardOverOnly
    }
    SSOK_Expense_BudgetDashboard_RefreshList()
    SSOK_Expense_BudgetDashboard_RefreshPurposeList()
    SSOK_Expense_BudgetDashboard_RefreshGeneralLists()
    SSOK_Expense_BudgetDashboard_RefreshWorkExpenseList()
    SSOK_Expense_BudgetDashboard_FillCost()
    SSOK_Expense_BudgetDashboard_FillOver()
    SSOK_Expense_BudgetDashboard_FillBalance("Pending")
    SSOK_Expense_BudgetDashboard_FillBalance("Unused")
    for _, resource in ["목적재원", "일반재원", "업무추진비"]
    {
        rows := resource = "업무추진비" ? SSOK_Expense_BudgetDashboard_BuildWorkExpenseEntries() : SSOK_Expense_BudgetDashboard_BuildEntries("재원별", resource)
        current := 0, commit := 0, paid := 0
        for _, row in rows
            current += row.current, commit += row.commit, paid += row.paid
        summary := resource . " 조회 합계  |  현액 " . SSOK_Expense_FormatNumber(current)
            . "원  |  원인행위 " . SSOK_Expense_FormatNumber(commit)
            . "원  |  예산잔액 " . SSOK_Expense_FormatNumber(current - commit)
            . "원  |  지급 " . SSOK_Expense_FormatNumber(paid) . "원"
        control := "SSOK_BudgetDashboard" . (resource = "목적재원" ? "Purpose" : resource = "일반재원" ? "General" : "Work") . "Total"
        GuiControl, SSOKBudgetDashboard:, %control%, %summary%
    }
    SSOK_Expense_BudgetDashboard_UpdateSections()
    SSOK_Expense_BudgetDashboard_RefreshScope()
}

SSOK_Expense_BudgetDashboard_RefreshScope()
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardSearch, SSOK_BudgetDashboardManagerSearch
    p := SSOK_Expense_BudgetDashboard_FilterTotals()
    scope := "조회 " . p.rowCount . " / 전체 " . SSOK_BudgetDashboardParsed.rowCount . "건  |  초과집행 " . p.overCount . "건"
    if (Trim(SSOK_BudgetDashboardSearch) != "")
        scope .= "  |  사업명: " . Trim(SSOK_BudgetDashboardSearch)
    if (Trim(SSOK_BudgetDashboardManagerSearch) != "")
        scope .= "  |  담당자: " . Trim(SSOK_BudgetDashboardManagerSearch)
    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardScopeStatus, %scope%
}

SSOK_Expense_BudgetDashboard_SetKpi(title, total, detail)
{
    global SSOK_BudgetDashboardKpiControls
    handles := SSOK_BudgetDashboardKpiControls[title]
    GuiControl, SSOKBudgetDashboard:, % handles[1], %total%
    GuiControl, SSOKBudgetDashboard:, % handles[2], %detail%
    color := SubStr(total, 1, 1) = "-" ? "C62828" : handles[3]
    GuiControl, SSOKBudgetDashboard:+c%color%, % handles[1]
}

SSOK_Expense_BudgetDashboard_SetIcon(hwnd)
{
    static smallIcon := 0, largeIcon := 0
    if (!smallIcon)
    {
        iconPath := A_Temp . "\SSOK_BudgetIcon_" . DllCall("GetCurrentProcessId") . ".ico"
        FileInstall, ssok.ico, %iconPath%, 1
        if !ErrorLevel
        {
            smallIcon := DllCall("LoadImageW", "Ptr", 0, "WStr", iconPath, "UInt", 1, "Int", 16, "Int", 16, "UInt", 0x10, "Ptr")
            largeIcon := DllCall("LoadImageW", "Ptr", 0, "WStr", iconPath, "UInt", 1, "Int", 32, "Int", 32, "UInt", 0x10, "Ptr")
            FileDelete, %iconPath%
        }
    }
    if (smallIcon)
        DllCall("SendMessageW", "Ptr", hwnd, "UInt", 0x80, "Ptr", 0, "Ptr", smallIcon)
    if (largeIcon)
        DllCall("SendMessageW", "Ptr", hwnd, "UInt", 0x80, "Ptr", 1, "Ptr", largeIcon)
}

SSOK_Expense_BudgetDashboard_UpdateColors(listViewName, entries := "", category := "", viewMode := "")
{
    global SSOK_BudgetDashboardRowColors, SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardHeaderSort
    GuiControlGet, handle, SSOKBudgetDashboard:Hwnd, %listViewName%
    Gui, SSOKBudgetDashboard:ListView, %listViewName%
    businessBalances := {}
    if (category = "국고사업" || category = "목적사업")
        for _, row in SSOK_Expense_BudgetDashboard_FilterRows()
            if (row.resourceType = "목적재원" && row.purposeCategory = category)
            {
                if !businessBalances.HasKey(row.business)
                    businessBalances[row.business] := 0
                businessBalances[row.business] += row.current - row.commit
            }
    styles := []
    Loop, % LV_GetCount()
    {
        index := A_Index
        style := {negative:{}, red:false, yellow:0}
        Loop, % LV_GetCount("Column")
        {
            column := A_Index
            LV_GetText(value, index, column)
            if RegExMatch(value, "^-\d[\d,]*(?:\.\d+)?%?$")
                style.negative[column] := true
        }
        if (listViewName = "SSOK_BudgetDashboardOverLV")
        {
            LV_GetText(value, index, 1)
            style.red := value = "초과"
        }
        if ((category = "국고사업" || category = "목적사업") && viewMode != "원가통계비목별")
        {
            entry := entries[index]
            threshold := category = "국고사업" ? 10 : 100000
            if (businessBalances[entry.business] >= threshold)
                style.yellow := 9
        }
        styles.Push(style)
    }
    SSOK_BudgetDashboardRowColors[handle] := styles
    previous := SSOK_BudgetDashboardHeaderSort[handle]
    if (previous.column)
        SSOK_Expense_BudgetDashboard_SortColumn(listViewName, previous.column, true)
    GuiControl, SSOKBudgetDashboard:+Redraw, %listViewName%
}

SSOK_Expense_BudgetDashboard_CustomDraw(wParam, lParam, msg, hwnd)
{
    global SSOK_BudgetDashboardRowColors, SSOK_BudgetDashboardFonts, SSOK_BudgetDashboardHeaders
    if (NumGet(lParam + 0, A_PtrSize * 2, "Int") != -12)
        return
    handle := NumGet(lParam + 0, 0, "Ptr")
    if !SSOK_BudgetDashboardRowColors.HasKey(handle)
        return
    stageOffset := A_PtrSize = 8 ? 24 : 12
    stage := NumGet(lParam + 0, stageOffset, "UInt")
    if (stage = 1)
        return 0x20
    if (stage = 0x10001)
        return 0x20
    if (stage != 0x30001)
        return
    row := NumGet(lParam + 0, A_PtrSize = 8 ? 56 : 36, "UPtr") + 1
    column := NumGet(lParam + 0, A_PtrSize = 8 ? 88 : 56, "Int") + 1
    style := SSOK_BudgetDashboardRowColors[handle][row]
    textColor := style.negative.HasKey(column) ? 0x0000CC : 0x000000
    background := style.red ? 0xDADAFF : (style.yellow = column ? 0x99FFFF : 0xFFFFFF)
    NumPut(textColor, lParam + 0, A_PtrSize = 8 ? 80 : 48, "UInt")
    NumPut(background, lParam + 0, A_PtrSize = 8 ? 84 : 52, "UInt")
    if (style.negative.HasKey(column))
    {
        if !SSOK_BudgetDashboardFonts.HasKey(handle)
        {
            SendMessage, 0x31, 0, 0,, ahk_id %handle%
            VarSetCapacity(logfont, 92, 0)
            DllCall("GetObjectW", "Ptr", ErrorLevel, "Int", 92, "Ptr", &logfont)
            NumPut(700, logfont, 16, "Int")
            SSOK_BudgetDashboardFonts[handle] := DllCall("CreateFontIndirectW", "Ptr", &logfont, "Ptr")
        }
        hdc := NumGet(lParam + 0, A_PtrSize = 8 ? 32 : 16, "Ptr")
        DllCall("SelectObject", "Ptr", hdc, "Ptr", SSOK_BudgetDashboardFonts[handle])
        return 2
    }
    SendMessage, 0x31, 0, 0,, ahk_id %handle%
    hdc := NumGet(lParam + 0, A_PtrSize = 8 ? 32 : 16, "Ptr")
    DllCall("SelectObject", "Ptr", hdc, "Ptr", ErrorLevel)
    return 2
}

SSOK_Expense_BudgetDashboard_AddTopSummary(listViewName, widths, posX, posY, posW, posH)
{
    global SSOK_BudgetDashboardSummaryControls
    controls := []
    x := posX
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    for index, width in widths
    {
        ; Stop at the visible table edge; preserve the numeric columns' alignment.
        visibleWidth := Min(width, posX + posW - x)
        if (visibleWidth <= 0)
            break
        alignment := index = 1 ? "" : "Right"
        Gui, SSOKBudgetDashboard:Add, Text, x%x% y%posY% w%visibleWidth% h26 +0x200 %alignment% c005BAC +Hwndhandle,
        controls.Push(handle)
        x += width
    }
    SSOK_BudgetDashboardSummaryControls[listViewName] := controls
    SSOK_Expense_BudgetDashboard_SetHeader(listViewName)
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
}

SSOK_Expense_BudgetDashboard_SetTopSummary(listViewName, firstAmountColumn, current, commit, paid, purpose := "", general := "")
{
    global SSOK_BudgetDashboardSummaryControls
    values := [SSOK_Expense_FormatNumber(current), SSOK_Expense_FormatNumber(commit)
        , SSOK_Expense_FormatNumber(paid), SSOK_Expense_FormatNumber(commit - paid)
        , SSOK_Expense_FormatNumber(current - commit), SSOK_Expense_BudgetDashboard_FormatRate(current, commit)]
    if (purpose != "" || general != "")
        values.Push(SSOK_Expense_FormatNumber(purpose), SSOK_Expense_FormatNumber(general))
    for index, handle in SSOK_BudgetDashboardSummaryControls[listViewName]
    {
        valueIndex := index - firstAmountColumn + 1
        value := index = 1 ? "조회 합계" : (valueIndex >= 1 && valueIndex <= values.Length() ? values[valueIndex] : "")
        color := SubStr(value, 1, 1) = "-" ? "CC0000" : "005BAC"
        GuiControl, SSOKBudgetDashboard:+c%color%, %handle%
        GuiControl, SSOKBudgetDashboard:, %handle%, %value%
    }
}

SSOK_Expense_BudgetDashboard_CompactResourceText(label, current, commit, paid)
{
    return label . " A" . SSOK_Expense_FormatNumber(current)
        . " B" . SSOK_Expense_FormatNumber(commit) . "(" . SSOK_Expense_BudgetDashboard_FormatRate(current, commit) . ")"
        . " C" . SSOK_Expense_FormatNumber(paid) . "(" . SSOK_Expense_BudgetDashboard_FormatRate(current, paid) . ")"
        . " 잔" . SSOK_Expense_FormatNumber(current - paid)
}

SSOK_Expense_BudgetDashboard_AddSplitKpi(x, y, w, title, totalText, generalText, purposeText, valueColor)
{
    global SSOK_BudgetDashboardKpiControls
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, GroupBox, x%x% y%y% w%w% h78, %title%
    valueX := x + 8
    valueY := y + 19
    valueW := w - 16
    Gui, SSOKBudgetDashboard:Font, s10 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x%valueX% y%valueY% w%valueW% h24 Center c%valueColor% +HwndtotalHandle, %totalText%
    detailY := y + 45
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    detailText := generalText . "`n" . purposeText
    Gui, SSOKBudgetDashboard:Add, Text, x%valueX% y%detailY% w%valueW% h30 Center c555555 +HwnddetailHandle, %detailText%
    SSOK_BudgetDashboardKpiControls[title] := [totalHandle, detailHandle, valueColor]
}

SSOK_Expense_BudgetDashboard_AddKpi(x, y, w, title, value, valueColor)
{
    Gui, SSOKBudgetDashboard:Font, s8 Norm, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, GroupBox, x%x% y%y% w%w% h68, %title%
    valueX := x + 10
    valueY := y + 27
    valueW := w - 20
    Gui, SSOKBudgetDashboard:Font, s11 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x%valueX% y%valueY% w%valueW% h26 Center c%valueColor%, %value%
}

SSOK_Expense_BudgetDashboard_AddResourceKpi(x, y, w, title, value, valueColor)
{
    Gui, SSOKBudgetDashboard:Font, s8 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, GroupBox, x%x% y%y% w%w% h56, %title%
    valueX := x + 12
    valueY := y + 23
    valueW := w - 24
    Gui, SSOKBudgetDashboard:Font, s10 Bold, Malgun Gothic
    Gui, SSOKBudgetDashboard:Add, Text, x%valueX% y%valueY% w%valueW% h24 Center c%valueColor%, %value%
}

SSOK_Expense_BudgetDashboard_RefreshList()
{
    global SSOK_BudgetDashboardParsed, SSOK_BudgetDashboardSubtotal
    global SSOK_BudgetDashboardViewChoice, SSOK_BudgetDashboardSearch, SSOK_BudgetDashboardManagerSearch
    global SSOK_BudgetDashboardSortChoice, SSOK_BudgetDashboardResourceChoice
    global SSOK_BudgetDashboardHideZero, SSOK_BudgetDashboardOverOnly
    global SSOK_BudgetDashboardListStatus

    if !IsObject(SSOK_BudgetDashboardParsed)
        return

    Gui, SSOKBudgetDashboard:Default
    GuiControlGet, listHwnd, SSOKBudgetDashboard:Hwnd, SSOK_BudgetDashboardMainLV
    if (!listHwnd)
        return
    Gui, SSOKBudgetDashboard:Submit, NoHide
    viewMode := SSOK_BudgetDashboardViewChoice
    sortMode := SSOK_BudgetDashboardSortChoice
    resourceMode := SSOK_BudgetDashboardResourceChoice
    hideZero := SSOK_BudgetDashboardHideZero
    overOnly := SSOK_BudgetDashboardOverOnly

    entries := SSOK_Expense_BudgetDashboard_BuildEntries(SSOK_BudgetDashboardSubtotal ? "재원구분별" : viewMode, resourceMode)
    SSOK_Expense_BudgetDashboard_SortEntries(entries, sortMode)

    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, SSOK_BudgetDashboardMainLV
    GuiControl, SSOKBudgetDashboard:-Redraw, SSOK_BudgetDashboardMainLV
    LV_Delete()

    shown := 0
    shownCurrent := 0
    shownCommit := 0
    shownPaid := 0
    shownOver := 0
    shownPurpose := 0, shownGeneral := 0

    for _, entry in entries
    {
        if (hideZero && entry.current = 0 && entry.commit = 0 && entry.paid = 0)
            continue
        if (overOnly && !(entry.commit > entry.current))
            continue

        LV_Add("", entry.business, entry.subItem, entry.calc, entry.cost
            , SSOK_Expense_FormatNumber(entry.current), SSOK_Expense_FormatNumber(entry.commit), SSOK_Expense_FormatNumber(entry.paid), SSOK_Expense_FormatNumber(entry.commit - entry.paid), SSOK_Expense_FormatNumber(entry.current - entry.commit), SSOK_Expense_BudgetDashboard_FormatRate(entry.current, entry.commit)
            , SSOK_Expense_FormatNumber(entry.settle)
            , SSOK_Expense_FormatNumber(entry.general), entry.manager)

        shownPurpose += entry.settle, shownGeneral += entry.general
        shown++
        shownCurrent += entry.current
        shownCommit += entry.commit
        shownPaid += entry.paid
        if (entry.commit > entry.current)
            shownOver++
    }

    SSOK_Expense_BudgetDashboard_SetTopSummary("SSOK_BudgetDashboardMainLV", 5, shownCurrent, shownCommit, shownPaid, shownPurpose, shownGeneral)
    widths := [120,120,165,100,100,100,100,105,110,85,85,85,140]
    for col, width in widths
        LV_ModifyCol(col, (col >= 5 ? "Right " : "") . width)

    GuiControl, SSOKBudgetDashboard:+Redraw, SSOK_BudgetDashboardMainLV
    status := "표시 " . shown . "건"
    status .= "  |  예산현액 " . SSOK_Expense_FormatNumber(shownCurrent) . "원"
    status .= "  |  원인행위액 " . SSOK_Expense_FormatNumber(shownCommit) . "원"
    status .= "  |  원인행위 집행률 " . SSOK_Expense_BudgetDashboard_FormatRate(shownCurrent, shownCommit)
    status .= "  |  예산잔액 " . SSOK_Expense_FormatNumber(shownCurrent - shownCommit) . "원"
    status .= "  |  지급액 " . SSOK_Expense_FormatNumber(shownPaid) . "원"
    status .= "  |  지급 집행률 " . SSOK_Expense_BudgetDashboard_FormatRate(shownCurrent, shownPaid)
    status .= "  |  지출잔액 " . SSOK_Expense_FormatNumber(shownCurrent - shownPaid) . "원"
    status .= "  |  초과 " . shownOver . "건"
    GuiControl, SSOKBudgetDashboard:, SSOK_BudgetDashboardListStatus, %status%
    SSOK_Expense_BudgetDashboard_UpdateColors("SSOK_BudgetDashboardMainLV")
}

SSOK_Expense_BudgetDashboard_BuildEntries(viewMode, resourceMode := "전체", mergeLabor := false, sourceRows := "")
{
    global SSOK_BudgetDashboardParsed
    entries := []
    p := SSOK_BudgetDashboardParsed
    if !IsObject(sourceRows)
        sourceRows := SSOK_Expense_BudgetDashboard_FilterRows()

    if (viewMode = "산출내역별")
    {
        for _, row in sourceRows
        {
            if (resourceMode != "전체" && row.resourceType != resourceMode)
                continue
            managerText := (row.manager != "") ? row.manager : "담당자 없음"
            detailText := row.business . " / " . row.subItem . " / " . row.cost . " / " . managerText
            entries.Push({label:row.calc, business:row.business, subItem:row.subItem, calc:row.calc, cost:row.cost
                , manager:row.manager, detail:detailText
                , current:row.current
                , draft:row.draft
                , commit:row.commit
                , paid:row.paid
                , settle:row.settle
                , general:row.general
                , settleCommit:row.settleCommit
                , generalCommit:row.generalCommit
                , settlePaid:row.settlePaid
                , generalPaid:row.generalPaid})
        }
        return entries
    }

    groups := {}
    for _, row in sourceRows
    {
        if (resourceMode != "전체" && row.resourceType != resourceMode)
            continue
        if (viewMode = "재원별" || viewMode = "재원구분별")
        {
            label := row.resourceType
            if (viewMode = "재원구분별")
                label .= " / " . (row.resourceType = "목적재원" ? row.purposeCategory : row.generalCategory)
            key := label
            detailBase := ""
        }
        else if (viewMode = "세부항목별")
        {
            key := row.business . Chr(30) . row.subItem
            label := (row.subItem != "") ? row.subItem : "(세부항목 없음)"
            detailBase := row.business
        }
        else if (viewMode = "원가통계비목별")
        {
            label := (row.cost != "") ? row.cost : "(원가통계비목 없음)"
            if (mergeLabor && (InStr(label, "인건비") || InStr(label, "법정부담금")))
                label := "인건비"
            key := label
            detailBase := ""
        }
        else if (viewMode = "세부항목담당자별")
        {
            key := (row.manager != "") ? row.manager : "담당자 없음"
            label := key
            detailBase := ""
        }
        else
        {
            key := row.business
            label := (row.business != "") ? row.business : "(세부사업 없음)"
            detailBase := ""
        }

        if (key = "")
            continue

        if !IsObject(groups[key])
            groups[key] := {label:label, business:(viewMode = "원가통계비목별" ? "" : (viewMode = "세부항목별" ? row.business : label)), subItem:(viewMode = "세부항목별" ? row.subItem : ""), calc:"", cost:(viewMode = "원가통계비목별" ? label : ""), detailBase:detailBase, detail:"", manager:"", current:0, draft:0, commit:0, paid:0, settle:0, general:0, settleCommit:0, generalCommit:0, settlePaid:0, generalPaid:0, count:0}

        g := groups[key]
        g.manager := SSOK_Expense_BudgetDashboard_AppendManager(g.manager, row.manager)
        g.current += row.current
        g.draft += row.draft
        g.commit += row.commit
        g.paid += row.paid
        g.settle += row.settle
        g.general += row.general
        g.settleCommit += row.settleCommit
        g.generalCommit += row.generalCommit
        g.settlePaid += row.settlePaid
        g.generalPaid += row.generalPaid
        g.count++
    }

    for _, g in groups
    {
        if (g.detailBase != "")
            g.detail := g.detailBase . " / 산출내역 " . g.count . "건"
        else
            g.detail := "산출내역 " . g.count . "건"
        entries.Push(g)
    }

    return entries
}

SSOK_Expense_BudgetDashboard_ChoiceClick:
    SSOK_Expense_BudgetDashboard_ChooseButton(A_GuiControl)
return

SSOK_Expense_BudgetDashboard_AddChoiceButtons(control, labels, values, x, y, width, kind)
{
    static
    global SSOK_BudgetDashboardButtons, SSOK_BudgetDashboardButtonGroups
    names := StrSplit(labels, "|"), choices := StrSplit(values, "|")
    handles := []
    for index, label in names
    {
        buttonNumber := buttonNumber ? buttonNumber + 1 : 1
        buttonName := "SSOK_BudgetDashboardChoice" . buttonNumber
        Gui, SSOKBudgetDashboard:Add, Button, x%x% y%y% w%width% h26 v%buttonName% +Hwndhandle gSSOK_Expense_BudgetDashboard_ChoiceClick, %label%
        SSOK_BudgetDashboardButtons[handle] := {control:control, value:choices[index], kind:kind, label:label}
        SSOK_BudgetDashboardButtons[buttonName] := SSOK_BudgetDashboardButtons[handle]
        handles.Push(handle)
        x += width + 3
    }
    SSOK_BudgetDashboardButtonGroups[control] := handles
    SSOK_Expense_BudgetDashboard_MarkChoice(control)
}

SSOK_Expense_BudgetDashboard_MarkChoice(control)
{
    global SSOK_BudgetDashboardButtons, SSOK_BudgetDashboardButtonGroups
    GuiControlGet, selected, SSOKBudgetDashboard:, %control%
    for _, handle in SSOK_BudgetDashboardButtonGroups[control]
    {
        item := SSOK_BudgetDashboardButtons[handle]
        caption := (selected = item.value ? "● " : "") . item.label
        GuiControl, SSOKBudgetDashboard:, %handle%, %caption%
    }
}

SSOK_Expense_BudgetDashboard_ChooseButton(controlHandle)
{
    global SSOK_BudgetDashboardButtons
    ; Unnamed controls report their HWND through A_GuiControl.
    item := SSOK_BudgetDashboardButtons[controlHandle]
    if !IsObject(item)
        return
    control := item.control
    GuiControl, SSOKBudgetDashboard:ChooseString, %control%, % item.value
    SSOK_Expense_BudgetDashboard_MarkChoice(control)
    if (item.kind = "section")
        SSOK_Expense_BudgetDashboard_UpdateSections()
    else if (item.kind = "balanceView")
    {
        if (control = "SSOK_BudgetDashboardOverView")
            SSOK_Expense_BudgetDashboard_FillOver()
        else
            SSOK_Expense_BudgetDashboard_FillBalance(control = "SSOK_BudgetDashboardPendingView" ? "Pending" : "Unused")
    }
    else if (control = "SSOK_BudgetDashboardCostResource")
        SSOK_Expense_BudgetDashboard_FillCost()
    else if (control = "SSOK_BudgetDashboardViewChoice" || control = "SSOK_BudgetDashboardResourceChoice")
        SSOK_Expense_BudgetDashboard_RefreshList()
    else
        SSOK_Expense_BudgetDashboard_RefreshResourceControl(control)
}

SSOK_Expense_BudgetDashboard_HeaderClick:
    if (A_GuiEvent = "ColClick")
        SSOK_Expense_BudgetDashboard_SortColumn(A_GuiControl, A_EventInfo)
return

SSOK_Expense_BudgetDashboard_SortColumn(control, column, preserveDirection := false)
{
    global SSOK_BudgetDashboardRowColors, SSOK_BudgetDashboardHeaderSort
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, %control%
    GuiControlGet, handle, SSOKBudgetDashboard:Hwnd, %control%
    previous := SSOK_BudgetDashboardHeaderSort[handle]
    descending := preserveDirection ? previous.descending : (previous.column = column ? !previous.descending : false)
    SSOK_BudgetDashboardHeaderSort[handle] := {column:column, descending:descending}
    entries := [], numeric := true
    Loop, % LV_GetCount()
    {
        row := A_Index, cells := []
        Loop, % LV_GetCount("Column")
        {
            LV_GetText(value, row, A_Index)
            cells.Push(value)
        }
        value := cells[column]
        if !(value = "" || value = "초과" || RegExMatch(value, "^-?\d[\d,]*(?:\.\d+)?%?$"))
            numeric := false
        number := value = "초과" ? 1.0e99 : StrReplace(StrReplace(value, ","), "%") + 0
        entries.Push({cells:cells, label:value, current:descending ? number : -number, style:SSOK_BudgetDashboardRowColors[handle][row]})
    }
    SSOK_Expense_BudgetDashboard_SortEntries(entries, numeric ? "현액 큰순" : (descending ? "문자 역순" : "이름순"))
    GuiControl, SSOKBudgetDashboard:-Redraw, %control%
    LV_Delete()
    styles := []
    for _, entry in entries
    {
        LV_Add("", entry.cells*)
        styles.Push(entry.style)
    }
    SSOK_BudgetDashboardRowColors[handle] := styles
    GuiControl, SSOKBudgetDashboard:+Redraw, %control%
}

SSOK_Expense_BudgetDashboard_SelectSection:
    SSOK_Expense_BudgetDashboard_UpdateSections()
return

SSOK_Expense_BudgetDashboard_UpdateSections()
{
    global SSOK_BudgetDashboardSummaryControls, SSOK_BudgetDashboardButtonGroups
    GuiControlGet, page, SSOKBudgetDashboard:, SSOK_BudgetDashboardTab
    GuiControlGet, purpose, SSOKBudgetDashboard:, SSOK_BudgetDashboardPurposeSubTab
    GuiControlGet, general, SSOKBudgetDashboard:, SSOK_BudgetDashboardGeneralSubTab
    GuiControlGet, work, SSOKBudgetDashboard:, SSOK_BudgetDashboardWorkSubTab
    groups := [["PurposeAll", "목적재원 관리", "전체", purpose]
        , ["GeneralAll", "일반재원 관리", "전체", general]
        , ["WorkAll", "업무추진비 관리", "전체", work]
        , ["PurposeProject", "목적재원 관리", "목적사업", purpose]
        , ["PurposeNational", "목적재원 관리", "국고보조금", purpose]
        , ["PurposeUser", "목적재원 관리", "수익자", purpose]
        , ["Future", "일반재원 관리", "미래", general]
        , ["Special", "일반재원 관리", "특성", general]
        , ["Integrated", "일반재원 관리", "통합", general]
        , ["General", "일반재원 관리", "일반", general]
        , ["WorkGeneral", "업무추진비 관리", "일반", work]
        , ["WorkPurpose", "업무추진비 관리", "목적", work]]
    for _, group in groups
    {
        action := (page = group[2] && group[3] = group[4]) ? "Show" : "Hide"
        suffixes := InStr(group[1], "Work") = 1 ? ["LV", "Export"] : ["Label", "LV", "Export"]
        for _, suffix in suffixes
        {
            control := "SSOK_BudgetDashboard" . group[1] . suffix
            GuiControl, SSOKBudgetDashboard:%action%, %control%
        }
        for _, handle in SSOK_BudgetDashboardButtonGroups["SSOK_BudgetDashboard" . group[1] . "View"]
            GuiControl, SSOKBudgetDashboard:%action%, %handle%
        for _, handle in SSOK_BudgetDashboardSummaryControls["SSOK_BudgetDashboard" . group[1] . "LV"]
            GuiControl, SSOKBudgetDashboard:%action%, %handle%
    }
}

SSOK_Expense_BudgetDashboard_RefreshResourceControl(control)
{
    configs := {}
    configs["PurposeAll"] := ["목적재원", "", "목적재원 전체"]
    configs["GeneralAll"] := ["일반재원", "", "일반재원 전체"]
    configs["PurposeProject"] := ["목적재원", "목적사업", "목적사업"]
    configs["PurposeNational"] := ["목적재원", "국고사업", "국고보조금"]
    configs["PurposeUser"] := ["목적재원", "수익자", "수익자"]
    configs["Future"] := ["일반재원", "미래", "미래"]
    configs["Special"] := ["일반재원", "특성", "특성"]
    configs["Integrated"] := ["일반재원", "통합", "통합"]
    configs["General"] := ["일반재원", "일반", "일반"]
    for name, config in configs
    {
        base := "SSOK_BudgetDashboard" . name
        if (control != base . "View" && control != base . "Sort")
            continue
        GuiControlGet, view, SSOKBudgetDashboard:, %base%View
        SSOK_Expense_BudgetDashboard_FillResourceCategory(config[1], config[2], view, base . "LV", base . "Status", config[3])
        break
    }
}

SSOK_Expense_BudgetDashboard_RefreshPurposeList()
{
    global SSOK_BudgetDashboardParsed
    global SSOK_BudgetDashboardPurposeProjectView, SSOK_BudgetDashboardPurposeNationalView, SSOK_BudgetDashboardPurposeUserView
    if !IsObject(SSOK_BudgetDashboardParsed)
        return

    global SSOK_BudgetDashboardPurposeAllView
    Gui, SSOKBudgetDashboard:Submit, NoHide
    SSOK_Expense_BudgetDashboard_FillResourceCategory("목적재원", "", SSOK_BudgetDashboardPurposeAllView
        , "SSOK_BudgetDashboardPurposeAllLV", "SSOK_BudgetDashboardPurposeAllStatus", "목적재원 전체")
    SSOK_Expense_BudgetDashboard_FillResourceCategory("목적재원", "목적사업", SSOK_BudgetDashboardPurposeProjectView
        , "SSOK_BudgetDashboardPurposeProjectLV", "SSOK_BudgetDashboardPurposeProjectStatus", "목적사업")
    SSOK_Expense_BudgetDashboard_FillResourceCategory("목적재원", "국고사업", SSOK_BudgetDashboardPurposeNationalView
        , "SSOK_BudgetDashboardPurposeNationalLV", "SSOK_BudgetDashboardPurposeNationalStatus", "국고보조금")
    SSOK_Expense_BudgetDashboard_FillResourceCategory("목적재원", "수익자", SSOK_BudgetDashboardPurposeUserView
        , "SSOK_BudgetDashboardPurposeUserLV", "SSOK_BudgetDashboardPurposeUserStatus", "수익자")
}

SSOK_Expense_BudgetDashboard_RefreshGeneralLists()
{
    global SSOK_BudgetDashboardParsed
    global SSOK_BudgetDashboardFutureView, SSOK_BudgetDashboardSpecialView
    global SSOK_BudgetDashboardIntegratedView, SSOK_BudgetDashboardGeneralView
    if !IsObject(SSOK_BudgetDashboardParsed)
        return

    global SSOK_BudgetDashboardGeneralAllView
    Gui, SSOKBudgetDashboard:Submit, NoHide
    SSOK_Expense_BudgetDashboard_FillResourceCategory("일반재원", "", SSOK_BudgetDashboardGeneralAllView
        , "SSOK_BudgetDashboardGeneralAllLV", "SSOK_BudgetDashboardGeneralAllStatus", "일반재원 전체")
    SSOK_Expense_BudgetDashboard_FillResourceCategory("일반재원", "미래", SSOK_BudgetDashboardFutureView
        , "SSOK_BudgetDashboardFutureLV", "SSOK_BudgetDashboardFutureStatus", "미래")
    SSOK_Expense_BudgetDashboard_FillResourceCategory("일반재원", "특성", SSOK_BudgetDashboardSpecialView
        , "SSOK_BudgetDashboardSpecialLV", "SSOK_BudgetDashboardSpecialStatus", "특성")
    SSOK_Expense_BudgetDashboard_FillResourceCategory("일반재원", "통합", SSOK_BudgetDashboardIntegratedView
        , "SSOK_BudgetDashboardIntegratedLV", "SSOK_BudgetDashboardIntegratedStatus", "통합")
    SSOK_Expense_BudgetDashboard_FillResourceCategory("일반재원", "일반", SSOK_BudgetDashboardGeneralView
        , "SSOK_BudgetDashboardGeneralLV", "SSOK_BudgetDashboardGeneralStatus", "일반")
}

SSOK_Expense_BudgetDashboard_FillResourceCategory(resourceType, category, viewChoice, listViewName, statusControlName, displayCategory)
{
    viewMode := SSOK_Expense_BudgetDashboard_NormalizeManagementView(viewChoice)
    entries := SSOK_Expense_BudgetDashboard_BuildResourceManagementEntries(resourceType, category, viewMode)
    sortControl := StrReplace(listViewName, "LV", "Sort")
    GuiControlGet, sortMode, SSOKBudgetDashboard:, %sortControl%
    for _, entry in entries
        entry.label := entry.viewLabel
    SSOK_Expense_BudgetDashboard_SortEntries(entries, sortMode)

    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, %listViewName%
    GuiControl, SSOKBudgetDashboard:-Redraw, %listViewName%
    LV_Delete()

    totalBudget := 0
    totalCommit := 0
    totalPaid := 0
    for _, entry in entries
    {
        LV_Add("", viewMode = "원가통계비목별" ? "" : entry.business
            , (viewMode = "항목별" || viewMode = "내역별") ? entry.subItem : ""
            , viewMode = "내역별" ? entry.calc : ""
            , (viewMode = "내역별" || viewMode = "원가통계비목별") ? entry.cost : ""
            , SSOK_Expense_FormatNumber(entry.current), SSOK_Expense_FormatNumber(entry.commit), SSOK_Expense_FormatNumber(entry.paid), SSOK_Expense_FormatNumber(entry.commit - entry.paid), SSOK_Expense_FormatNumber(entry.current - entry.commit), SSOK_Expense_BudgetDashboard_FormatRate(entry.current, entry.commit)
            , entry.managers)
        totalBudget += entry.current
        totalCommit += entry.commit
        totalPaid += entry.paid
    }

    SSOK_Expense_BudgetDashboard_SetTopSummary(listViewName, 5, totalBudget, totalCommit, totalPaid)
    SSOK_Expense_BudgetDashboard_FormatResourceManagementColumns()
    GuiControl, SSOKBudgetDashboard:+Redraw, %listViewName%
    status := SSOK_Expense_BudgetDashboard_MakeDetailedSummary(displayCategory . " · " . viewMode . " 합계"
        , entries.Length(), totalBudget, totalCommit, totalPaid)
    GuiControl, SSOKBudgetDashboard:, %statusControlName%, %status%
    SSOK_Expense_BudgetDashboard_UpdateColors(listViewName, entries, category, viewMode)
}

SSOK_Expense_BudgetDashboard_NormalizeManagementView(viewChoice)
{
    if (viewChoice = "세부항목별" || viewChoice = "항목별")
        return "항목별"
    if (viewChoice = "세부내역별" || viewChoice = "내역별")
        return "내역별"
    if (viewChoice = "원가통계비목별")
        return viewChoice
    return "사업별"
}

SSOK_Expense_BudgetDashboard_FormatResourceManagementColumns()
{
    widths := [130,130,200,115,100,105,100,105,110,100,170]
    for col, width in widths
        LV_ModifyCol(col, (col >= 5 && col <= 10 ? "Right " : "") . width)
}

SSOK_Expense_BudgetDashboard_BuildResourceManagementEntries(resourceType, category, viewMode)
{
    global SSOK_BudgetDashboardParsed
    groups := {}
    entries := []

    for _, row in SSOK_Expense_BudgetDashboard_FilterRows()
    {
        if (row.resourceType != resourceType)
            continue

        if (resourceType = "목적재원")
        {
            if (category != "" && row.purposeCategory != category)
                continue
        }
        else
        {
            if (category != "" && row.generalCategory != category)
                continue
        }

        business := (row.business != "") ? row.business : "(세부사업 없음)"
        subItem := (row.subItem != "") ? row.subItem : "(세부항목 없음)"
        calc := (row.calc != "") ? row.calc : "(산출내역 없음)"

        if (viewMode = "내역별")
        {
            key := business . Chr(30) . subItem . Chr(30) . row.cost . Chr(30) . calc
            viewLabel := business . " > " . subItem . " > " . calc . " > " . row.cost
        }
        else if (viewMode = "원가통계비목별")
        {
            key := row.cost != "" ? row.cost : "(원가통계비목 없음)"
            viewLabel := key
        }
        else if (viewMode = "항목별")
        {
            key := business . Chr(30) . subItem
            viewLabel := business . " > " . subItem
        }
        else
        {
            key := business
            viewLabel := business
        }

        if !IsObject(groups[key])
            groups[key] := {category:category
                , groupName:(resourceType = "일반재원" ? row.generalGroupName : category)
                , business:business
                , subItem:subItem
                , calc:calc
                , cost:row.cost
                , viewLabel:viewLabel
                , current:0
                , commit:0
                , paid:0
                , managers:""}

        g := groups[key]
        g.manager := SSOK_Expense_BudgetDashboard_AppendManager(g.manager, row.manager)
        g.current += row.current
        g.commit += row.commit
        g.paid += row.paid
        g.managers := SSOK_Expense_BudgetDashboard_AppendManager(g.managers, row.manager)
    }

    for _, g in groups
    {
        if (g.managers = "")
            g.managers := "담당자 없음"
        entries.Push(g)
    }
    return entries
}

SSOK_Expense_BudgetDashboard_RefreshWorkExpenseList()
{
    global SSOK_BudgetDashboardParsed
    if !IsObject(SSOK_BudgetDashboardParsed)
        return

    SSOK_Expense_BudgetDashboard_FillWorkExpenseCategory("", "SSOK_BudgetDashboardWorkAllLV", "SSOK_BudgetDashboardWorkAllStatus")
    SSOK_Expense_BudgetDashboard_FillWorkExpenseCategory("일반재원", "SSOK_BudgetDashboardWorkGeneralLV", "SSOK_BudgetDashboardWorkGeneralStatus")
    SSOK_Expense_BudgetDashboard_FillWorkExpenseCategory("목적재원", "SSOK_BudgetDashboardWorkPurposeLV", "SSOK_BudgetDashboardWorkPurposeStatus")
}

SSOK_Expense_BudgetDashboard_FillWorkExpenseCategory(resourceType, listViewName, statusControlName)
{
    entries := SSOK_Expense_BudgetDashboard_BuildWorkExpenseEntries(resourceType)
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, %listViewName%
    LV_Delete()

    totalBudget := 0
    totalCommit := 0
    totalPaid := 0
    for _, entry in entries
    {
        LV_Add("", entry.business, entry.subItem, entry.calc, entry.cost
            , SSOK_Expense_FormatNumber(entry.current), SSOK_Expense_FormatNumber(entry.commit), SSOK_Expense_FormatNumber(entry.paid), SSOK_Expense_FormatNumber(entry.commit - entry.paid), SSOK_Expense_FormatNumber(entry.current - entry.commit), SSOK_Expense_BudgetDashboard_FormatRate(entry.current, entry.commit)
            , entry.manager)
        totalBudget += entry.current
        totalCommit += entry.commit
        totalPaid += entry.paid
    }

    SSOK_Expense_BudgetDashboard_SetTopSummary(listViewName, 5, totalBudget, totalCommit, totalPaid)
    SSOK_Expense_BudgetDashboard_FormatResourceManagementColumns()

    label := resourceType = "" ? "업무추진비 전체 합계" : "업무추진비 " . resourceType . " 합계"
    status := SSOK_Expense_BudgetDashboard_MakeDetailedSummary(label, entries.Length(), totalBudget, totalCommit, totalPaid)
    GuiControl, SSOKBudgetDashboard:, %statusControlName%, %status%
    SSOK_Expense_BudgetDashboard_UpdateColors(listViewName)
}

SSOK_Expense_BudgetDashboard_BuildWorkExpenseEntries(resourceType := "")
{
    global SSOK_BudgetDashboardParsed
    entries := []

    for _, row in SSOK_Expense_BudgetDashboard_FilterRows()
    {
        if !InStr(row.cost, "업무추진비")
            continue
        if (resourceType != "" && row.resourceType != resourceType)
            continue
        entries.Push({cost:row.cost
            , business:row.business
            , subItem:row.subItem
            , calc:row.calc
            , current:row.current
            , commit:row.commit
            , paid:row.paid
            , manager:(row.manager != "" ? row.manager : "담당자 없음")})
    }
    return entries
}

SSOK_Expense_BudgetDashboard_MakeDetailedSummary(label, count, current, commit, paid)
{
    return label . " " . count . "건"
        . "  |  예산현액 " . SSOK_Expense_FormatNumber(current) . "원"
        . "  |  원인행위액 " . SSOK_Expense_FormatNumber(commit) . "원"
        . "  |  원인행위 집행률 " . SSOK_Expense_BudgetDashboard_FormatRate(current, commit)
        . "  |  예산잔액 " . SSOK_Expense_FormatNumber(current - commit) . "원"
        . "  |  지급액 " . SSOK_Expense_FormatNumber(paid) . "원"
        . "  |  지급 집행률 " . SSOK_Expense_BudgetDashboard_FormatRate(current, paid)
        . "  |  지출잔액 " . SSOK_Expense_FormatNumber(current - paid) . "원"
}

SSOK_Expense_BudgetDashboard_AppendManager(currentText, manager)
{
    names := [], seen := {}
    for _, name in StrSplit(currentText . "," . manager, ",")
    {
        name := Trim(name)
        if (name = "" || seen.HasKey(name))
            continue
        seen[name] := true
        names.Push(name)
    }
    result := ""
    for _, name in names
        result .= (result = "" ? "" : ", ") . name
    return result
}

SSOK_Expense_BudgetDashboard_SortResourceManagementEntries(ByRef entries)
{
    for _, entry in entries
        entry.label := entry.viewLabel != "" ? entry.viewLabel : entry.category . " / " . entry.groupName . " / " . entry.business . " / " . entry.subItem
    SSOK_Expense_BudgetDashboard_SortEntries(entries, "이름순")
}

SSOK_Expense_BudgetDashboard_SortEntries(ByRef entries, sortMode)
{
    count := entries.Length()
    width := 1
    while (width < count)
    {
        merged := []
        start := 1
        while (start <= count)
        {
            i := start
            middle := Min(start + width, count + 1)
            j := middle
            finish := Min(start + width * 2, count + 1)
            while (i < middle || j < finish)
            {
                if (j >= finish || (i < middle && !SSOK_Expense_BudgetDashboard_ShouldSwap(entries[i], entries[j], sortMode)))
                    merged.Push(entries[i++])
                else
                    merged.Push(entries[j++])
            }
            start += width * 2
        }
        entries := merged
        width *= 2
    }
}

SSOK_Expense_BudgetDashboard_ShouldSwap(a, b, sortMode)
{
    if (sortMode = "문자 역순")
        return (a.label < b.label)
    if (sortMode = "이름순")
        return (a.label > b.label)

    if (sortMode = "미지출액 큰순")
    {
        va := a.commit - a.paid, vb := b.commit - b.paid
        return va = vb ? (a.label > b.label) : (va < vb)
    }
    if (sortMode = "불용액 우선순")
    {
        va := Max(0, SSOK_Expense_BudgetDashboard_RateSortValue(a.current, a.commit))
        vb := Max(0, SSOK_Expense_BudgetDashboard_RateSortValue(b.current, b.commit))
        if (va != vb)
            return va > vb
        va := a.current - a.commit, vb := b.current - b.commit
        return va = vb ? (a.label > b.label) : (va < vb)
    }
    if (sortMode = "품의액 큰순")
    {
        va := a.draft
        vb := b.draft
        descending := true
    }
    else if (sortMode = "원인행위 큰순")
    {
        va := a.commit
        vb := b.commit
        descending := true
    }
    else if (sortMode = "집행률 높은순" || sortMode = "집행률 낮은순")
    {
        va := SSOK_Expense_BudgetDashboard_RateSortValue(a.current, a.commit)
        vb := SSOK_Expense_BudgetDashboard_RateSortValue(b.current, b.commit)
        descending := (sortMode = "집행률 높은순")
    }
    else if (sortMode = "지급액 큰순" || sortMode = "잔액 큰순")
    {
        va := sortMode = "지급액 큰순" ? a.paid : a.current - a.commit
        vb := sortMode = "지급액 큰순" ? b.paid : b.current - b.commit
        descending := true
    }
    else if (sortMode = "목적재원 큰순")
    {
        va := a.settle
        vb := b.settle
        descending := true
    }
    else if (sortMode = "목적 집행률 높은순")
    {
        va := SSOK_Expense_BudgetDashboard_RateSortValue(a.settle, a.settleCommit)
        vb := SSOK_Expense_BudgetDashboard_RateSortValue(b.settle, b.settleCommit)
        descending := true
    }
    else if (sortMode = "일반재원 큰순")
    {
        va := a.general
        vb := b.general
        descending := true
    }
    else if (sortMode = "일반 집행률 높은순")
    {
        va := SSOK_Expense_BudgetDashboard_RateSortValue(a.general, a.generalCommit)
        vb := SSOK_Expense_BudgetDashboard_RateSortValue(b.general, b.generalCommit)
        descending := true
    }
    else
    {
        va := a.current
        vb := b.current
        descending := true
    }

    if (va = vb)
        return (a.label > b.label)

    if (descending)
        return (va < vb)
    return (va > vb)
}

SSOK_Expense_BudgetDashboard_RateSortValue(current, commit)
{
    if (current = 0)
    {
        if (commit > 0)
            return 1000000000
        return 0
    }
    return commit / current * 100
}

SSOK_Expense_BudgetDashboard_FormatRate(current, commit)
{
    if (current = 0)
    {
        if (commit > 0)
            return "초과"
        return "0.00%"
    }
    return Format("{:.2f}%", commit / current * 100)
}

SSOK_Expense_BudgetDashboard_XmlText(value)
{
    value := RegExReplace(value, "[\x00-\x08\x0B\x0C\x0E-\x1F]", "")
    return StrReplace(StrReplace(StrReplace(StrReplace(value, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"), """", "&quot;")
}

SSOK_Expense_BudgetDashboard_ExportXml(listViewName, headers, outputPath)
{
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, %listViewName%
    columns := StrSplit(headers, "|")
    xml := "<?xml version=""1.0"" encoding=""UTF-8""?><?mso-application progid=""Excel.Sheet""?>"
        . "<Workbook xmlns=""urn:schemas-microsoft-com:office:spreadsheet"" xmlns:ss=""urn:schemas-microsoft-com:office:spreadsheet""><Worksheet ss:Name=""예산Dashboard""><Table>"
    Loop, % LV_GetCount() + 1
    {
        row := A_Index - 1
        xml .= "<Row>"
        for column, header in columns
        {
            if (row = 0)
                value := header
            else
                LV_GetText(value, row, column)
            numeric := row > 0 && RegExMatch(header, "액$|잔액$|재원$") && RegExMatch(value, "^-?\d[\d,]*(?:\.\d+)?$")
            if (numeric)
                value := StrReplace(value, ",")
            xml .= "<Cell><Data ss:Type=""" . (numeric ? "Number" : "String") . """>" . SSOK_Expense_BudgetDashboard_XmlText(value) . "</Data></Cell>"
        }
        xml .= "</Row>"
    }
    xml .= "</Table></Worksheet></Workbook>"
    file := FileOpen(outputPath, "w", "UTF-8")
    if !IsObject(file)
        throw Exception("파일을 저장할 수 없습니다: " . outputPath)
    written := file.Write(xml)
    file.Close()
    if (!written)
        throw Exception("XML 파일 쓰기 실패")
    return true
}

SSOK_Expense_BudgetDashboard_ExportListView(listViewName, exportName, headers, statusControlName := "")
{
    global SSOK_BudgetDashboardFilePath
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, %listViewName%
    if (LV_GetCount() < 1)
    {
        MsgBox, 48, 예산 DashBoard, 이 탭에 Excel로 추출할 자료가 없습니다.
        return false
    }
    SplitPath, SSOK_BudgetDashboardFilePath,, sourceDir
    if (sourceDir = "")
        sourceDir := A_Desktop
    FormatTime, stamp,, yyyyMMdd-HHmmss
    safeName := RegExReplace(exportName, "[\\/:*?<>|""\x00-\x1F]", "_")
    outputPath := sourceDir . "\예산Dashboard_" . safeName . "_" . stamp . "_" . A_MSec . ".xlsx"
    try
    {
        SSOK_Expense_BudgetDashboard_WriteXlsx(listViewName, headers, outputPath)
        Run, %outputPath%,, UseErrorLevel
        ToolTip, % "Excel 추출 완료: " . outputPath
        SetTimer, SSOKExpenseClearTip, -2000
        return true
    }
    catch e
    {
        MsgBox, 48, 예산 DashBoard, % "XLSX 저장 실패:`n" . e.Message
        return false
    }
}

SSOK_Expense_BudgetDashboard_WriteXlsx(listViewName, headers, outputPath)
{
    global SSOK_BudgetDashboardRowColors
    GuiControlGet, handle, SSOKBudgetDashboard:Hwnd, %listViewName%
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, %listViewName%
    columns := StrSplit(headers, "|")
    sheet := "<?xml version=""1.0"" encoding=""UTF-8""?><worksheet xmlns=""http://schemas.openxmlformats.org/spreadsheetml/2006/main""><sheetViews><sheetView workbookViewId=""0""><pane ySplit=""1"" topLeftCell=""A2"" activePane=""bottomLeft"" state=""frozen""/></sheetView></sheetViews><cols>"
    for col, header in columns
        sheet .= "<col min=""" . col . """ max=""" . col . """ width=""" . (RegExMatch(header, "액|잔액|집행률") ? 18 : 30) . """ customWidth=""1""/>"
    sheet .= "</cols><sheetData>"
    rowCount := LV_GetCount()
    Loop, % rowCount + 1
    {
        row := A_Index - 1
        sheet .= "<row r=""" . (row + 1) . """>"
        for col, header in columns
        {
            if (row = 0)
                value := header
            else
                LV_GetText(value, row, col)
            style := SSOK_BudgetDashboardRowColors[handle][row]
            fill := style.red ? 1 : (style.yellow = col ? 2 : 0)
            negative := style.negative.HasKey(col) ? 1 : 0
            baseStyle := 4 + (fill * 2 + negative) * 3
            number := row > 0 && RegExMatch(value, "^-?\d[\d,]*(?:\.\d+)?%?$") && RegExMatch(header, "액|잔액|집행률|재원")
            if (number)
            {
                percent := InStr(value, "%")
                value := StrReplace(StrReplace(value, ","), "%") + 0
                if (percent)
                    value /= 100
                sheet .= "<c s=""" . (baseStyle + (percent ? 2 : 1)) . """><v>" . value . "</v></c>"
            }
            else
                sheet .= "<c t=""inlineStr"" s=""" . (row = 0 ? 3 : baseStyle) . """><is><t xml:space=""preserve"">" . SSOK_Expense_BudgetDashboard_XmlText(value) . "</t></is></c>"
        }
        sheet .= "</row>"
    }
    lastColumn := "", col := columns.Length()
    while (col > 0)
    {
        col--
        lastColumn := Chr(65 + Mod(col, 26)) . lastColumn
        col := Floor(col / 26)
    }
    sheet .= "</sheetData><autoFilter ref=""A1:" . lastColumn . (rowCount + 1) . """/></worksheet>"
    root := A_Temp . "\SSOK_BudgetXlsx_" . DllCall("GetCurrentProcessId") . "_" . A_TickCount
    package := root . "\package"
    FileCreateDir, %package%\_rels
    FileCreateDir, %package%\xl\_rels
    FileCreateDir, %package%\xl\worksheets
    parts := {}
    parts["[Content_Types].xml"] := "<Types xmlns=""http://schemas.openxmlformats.org/package/2006/content-types""><Default Extension=""rels"" ContentType=""application/vnd.openxmlformats-package.relationships+xml""/><Default Extension=""xml"" ContentType=""application/xml""/><Override PartName=""/xl/workbook.xml"" ContentType=""application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml""/><Override PartName=""/xl/worksheets/sheet1.xml"" ContentType=""application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml""/><Override PartName=""/xl/styles.xml"" ContentType=""application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml""/></Types>"
    parts["_rels\.rels"] := "<Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships""><Relationship Id=""rId1"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"" Target=""xl/workbook.xml""/></Relationships>"
    parts["xl\workbook.xml"] := "<workbook xmlns=""http://schemas.openxmlformats.org/spreadsheetml/2006/main"" xmlns:r=""http://schemas.openxmlformats.org/officeDocument/2006/relationships""><sheets><sheet name=""예산Dashboard"" sheetId=""1"" r:id=""rId1""/></sheets></workbook>"
    parts["xl\_rels\workbook.xml.rels"] := "<Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships""><Relationship Id=""rId1"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"" Target=""worksheets/sheet1.xml""/><Relationship Id=""rId2"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"" Target=""styles.xml""/></Relationships>"
    parts["xl\styles.xml"] := SSOK_Expense_BudgetDashboard_XlsxStyles()
    parts["xl\worksheets\sheet1.xml"] := sheet
    for path, content in parts
    {
        file := FileOpen(package . "\" . path, "w", "UTF-8")
        if !IsObject(file)
            throw Exception("임시 파일 생성 실패: " . path)
        file.Write(content), file.Close()
    }
    ; Literal PowerShell paths: embedded single quotes are doubled, never interpolated as code.
    ps := "$ErrorActionPreference = 'Stop'`r`nAdd-Type -AssemblyName System.IO.Compression.FileSystem`r`n"
        . "[IO.Compression.ZipFile]::CreateFromDirectory('" . StrReplace(package, "'", "''") . "', '" . StrReplace(outputPath, "'", "''") . "')`r`n"
    script := root . "\pack.ps1"
    file := FileOpen(script, "w", "UTF-8")
    file.Write(ps), file.Close()
    executable := A_WinDir . "\System32\WindowsPowerShell\v1.0\powershell.exe"
    RunWait, % """" . executable . """ -NoProfile -NonInteractive -ExecutionPolicy Bypass -File """ . script . """",, Hide UseErrorLevel
    result := ErrorLevel
    ; root is a unique child of A_Temp assembled solely from our process ID and tick count.
    FileRemoveDir, %root%, 1
    if (result != 0 || !FileExist(outputPath))
        throw Exception("XLSX 압축 저장 실패 (" . result . "): " . outputPath)
    return true
}

SSOK_Expense_BudgetDashboard_CopyCurrentView()
{
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, SSOK_BudgetDashboardMainLV
    rowCount := LV_GetCount()
    if (rowCount < 1)
    {
        MsgBox, 48, 예산 DashBoard, 복사할 표시 행이 없습니다.
        return
    }

    out := "세부사업`t세부항목`t세부내역`t원가통계비목`t예산현액`t계약금액 (원인행위)`t지급액`t미지출액 (지급대기)`t예산잔액 (불용예산액)`t집행률 (원인행위)`t목적재원`t일반재원`t담당자`r`n"
    Loop, %rowCount%
    {
        rowNo := A_Index
        line := ""
        Loop, 13
        {
            colNo := A_Index
            LV_GetText(cellText, rowNo, colNo)
            if (colNo > 1)
                line .= "`t"
            line .= cellText
        }
        out .= line . "`r`n"
    }

    Clipboard := out
    ClipWait, 1
    if ErrorLevel
    {
        MsgBox, 48, 예산 DashBoard, 현재 표를 클립보드에 복사하지 못했습니다.
        return
    }

    ToolTip, 현재 대시보드 표를 Excel 붙여넣기 형식으로 복사했습니다.
    SetTimer, SSOKExpenseClearTip, -1800
}

SSOK_Expense_BudgetDashboard_PickFile:
    FileSelectFile, chosen, 3,, 예산 Excel 파일 선택, Excel (*.xls; *.xlsx; *.xlsm)
    if (chosen != "")
        SSOK_Expense_BudgetDashboard_LoadFile(chosen)
return

SSOK_Expense_BudgetDashboard_ExportPending:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardPendingLV", "미지출액_관리", "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자")
return

SSOK_Expense_BudgetDashboard_ExportUnused:
    SSOK_Expense_BudgetDashboard_ExportListView("SSOK_BudgetDashboardUnusedLV", "불용액_관리", "세부사업|세부항목|세부내역|원가통계비목|예산현액|계약금액 (원인행위)|지급액|미지출액 (지급대기)|예산잔액 (불용예산액)|집행률 (원인행위)|담당자")
return

SSOK_Expense_BudgetDashboard_FillBalance(kind)
{
    name := "SSOK_BudgetDashboard" . kind . "LV"
    control := "SSOK_BudgetDashboard" . kind . "View"
    GuiControlGet, view, SSOKBudgetDashboard:, %control%
    qualifying := []
    for _, row in SSOK_Expense_BudgetDashboard_FilterRows()
    {
        amount := kind = "Pending" ? row.commit - row.paid : row.current - row.commit
        if (amount > 0)
            qualifying.Push(row)
    }
    entries := view = "산출내역별" ? qualifying : SSOK_Expense_BudgetDashboard_BuildEntries(view, "전체", false, qualifying)
    SSOK_Expense_BudgetDashboard_SortEntries(entries, kind = "Pending" ? "미지출액 큰순" : "불용액 우선순")
    Gui, SSOKBudgetDashboard:Default
    Gui, SSOKBudgetDashboard:ListView, %name%
    LV_Delete()
    current := 0, commit := 0, paid := 0
    for _, row in entries
    {
        LV_Add("", view = "원가통계비목별" ? "" : row.business
            , view = "세부사업별" || view = "원가통계비목별" ? "" : row.subItem
            , view = "산출내역별" ? row.calc : ""
            , view = "산출내역별" || view = "원가통계비목별" ? row.cost : ""
            , SSOK_Expense_FormatNumber(row.current), SSOK_Expense_FormatNumber(row.commit)
            , SSOK_Expense_FormatNumber(row.paid), SSOK_Expense_FormatNumber(row.commit - row.paid)
            , SSOK_Expense_FormatNumber(row.current - row.commit), SSOK_Expense_BudgetDashboard_FormatRate(row.current, row.commit), row.manager)
        current += row.current, commit += row.commit, paid += row.paid
    }
    SSOK_Expense_BudgetDashboard_FormatResourceManagementColumns()
    SSOK_Expense_BudgetDashboard_SetTopSummary(name, 5, current, commit, paid)
    SSOK_Expense_BudgetDashboard_UpdateColors(name)
}

SSOK_Expense_BudgetDashboard_SetHeader(name)
{
    global SSOK_BudgetDashboardHeaders, SSOK_BudgetDashboardFonts
    GuiControlGet, table, SSOKBudgetDashboard:Hwnd, %name%
    header := DllCall("SendMessageW", "Ptr", table, "UInt", 0x101F, "Ptr", 0, "Ptr", 0, "Ptr")
    font := DllCall("SendMessageW", "Ptr", table, "UInt", 0x31, "Ptr", 0, "Ptr", 0, "Ptr")
    VarSetCapacity(lf, 92, 0)
    DllCall("GetObjectW", "Ptr", font, "Int", 92, "Ptr", &lf)
    NumPut(-Round(28 * A_ScreenDPI / 96), lf, 0, "Int")
    tallFont := DllCall("CreateFontIndirectW", "Ptr", &lf, "Ptr")
    SSOK_BudgetDashboardFonts["header" . header] := tallFont
    static callback := RegisterCallback("SSOK_Expense_BudgetDashboard_HeaderProc", "", 4)
    original := DllCall("SetWindowLongPtrW", "Ptr", header, "Int", -4, "Ptr", callback, "Ptr")
    SSOK_BudgetDashboardHeaders[header] := {table:table, font:font, original:original}
    DllCall("SendMessageW", "Ptr", header, "UInt", 0x30, "Ptr", tallFont, "Ptr", 1)
    ; Recalculate the native header/list client layout using its new font height.
    GuiControl, SSOKBudgetDashboard:MoveDraw, %name%
}

SSOK_Expense_BudgetDashboard_HeaderProc(hwnd, msg, wParam, lParam)
{
    Critical
    global SSOK_BudgetDashboardHeaders
    info := SSOK_BudgetDashboardHeaders[hwnd]
    result := DllCall("CallWindowProcW", "Ptr", info.original, "Ptr", hwnd, "UInt", msg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    if (msg != 0xF)
        return result
    hdc := DllCall("GetDC", "Ptr", hwnd, "Ptr")
    previous := DllCall("SelectObject", "Ptr", hdc, "Ptr", info.font, "Ptr")
    count := DllCall("SendMessageW", "Ptr", hwnd, "UInt", 0x1200, "Ptr", 0, "Ptr", 0)
    Loop, %count%
    {
        index := A_Index - 1
        VarSetCapacity(rect, 16, 0)
        DllCall("SendMessageW", "Ptr", hwnd, "UInt", 0x1207, "Ptr", index, "Ptr", &rect)
        DllCall("FillRect", "Ptr", hdc, "Ptr", &rect, "Ptr", DllCall("GetSysColorBrush", "Int", 15, "Ptr"))
        DllCall("DrawEdge", "Ptr", hdc, "Ptr", &rect, "UInt", 4, "UInt", 4)
        VarSetCapacity(text, 1024, 0)
        VarSetCapacity(column, 56, 0)
        NumPut(4, column, 0, "UInt")
        NumPut(&text, column, 16, "Ptr")
        NumPut(512, column, 24, "Int")
        DllCall("SendMessageW", "Ptr", info.table, "UInt", 0x105F, "Ptr", index, "Ptr", &column)
        label := StrReplace(StrGet(&text, "UTF-16"), " (", "`n(")
        NumPut(NumGet(rect, 1*4, "Int") + 4, rect, 1*4, "Int")
        DllCall("SetBkMode", "Ptr", hdc, "Int", 1)
        DllCall("SetTextColor", "Ptr", hdc, "UInt", 0x000000)
        DllCall("DrawTextW", "Ptr", hdc, "WStr", label, "Int", -1, "Ptr", &rect, "UInt", 0x811)
    }
    DllCall("SelectObject", "Ptr", hdc, "Ptr", previous)
    DllCall("ReleaseDC", "Ptr", hwnd, "Ptr", hdc)
    return result
}

SSOK_Expense_BudgetDashboard_OverViewRefresh:
    SSOK_Expense_BudgetDashboard_FillOver()
return

SSOK_Expense_BudgetDashboard_PendingViewRefresh:
    SSOK_Expense_BudgetDashboard_FillBalance("Pending")
return

SSOK_Expense_BudgetDashboard_UnusedViewRefresh:
    SSOK_Expense_BudgetDashboard_FillBalance("Unused")
return

SSOK_Expense_G2B_OpenByCode(code)
{
    ; 사용자가 제공한 원래 나라장터 링크 형식 그대로 교육청 코드만 바꿉니다.
    url := "https://www.g2b.go.kr/link/FIUA006_01/single/?untySrchSeCd=BKOB&rowCnt=&instCd="
        . code
        . "&demaInstNm=&hghrkInstCd=" . code
        . "&prcmBsneAreaCd=%EC%A0%84%EC%B2%B4&prcmMthoSeCd=&frcpYn=N&laseYn=N&rsrvYn=N&chkInstCd=&urlSrchSeCd=hghrkInstCd"

    if IsFunc("SSOK_Tool_OpenUrlPreferred")
        Func("SSOK_Tool_OpenUrlPreferred").Call(url)
    else
        Run, %url%,, UseErrorLevel
}

SSOK_Expense_G2B_Show()
{
    global SSOK_ExpenseG2BOffice, SSOK_ExpenseG2BHwnd
    global SSOK_ExpenseToolsHwnd, SSOK_BetaReplaceX, SSOK_BetaReplaceY, SSOK_BetaReplaceW, SSOK_BetaReplaceH

    ; 호출한 업무용 도구 창의 실제 위치를 사용해 교육청 선택창을 표시합니다.
    x := ""
    y := ""
    betaW := ""
    betaH := ""

    if (SSOK_ExpenseToolsHwnd != "" && WinExist("ahk_id " . SSOK_ExpenseToolsHwnd))
        WinGetPos, x, y, betaW, betaH, ahk_id %SSOK_ExpenseToolsHwnd%

    if (x = "")
        x := SSOK_BetaReplaceX
    if (y = "")
        y := SSOK_BetaReplaceY
    if (betaW = "" || betaW < 170)
        betaW := (SSOK_BetaReplaceW != "" && SSOK_BetaReplaceW >= 170) ? SSOK_BetaReplaceW : 182

    Gui, SSOKExpenseTools:Destroy
    Gui, SSOKG2B:Destroy
    Gui, SSOKG2B:New, +AlwaysOnTop +ToolWindow +HwndSSOK_ExpenseG2BHwnd, 교육청 선택
    Gui, SSOKG2B:Color, F7FBFF
    Gui, SSOKG2B:Font, s8 Bold, Malgun Gothic

    innerW := betaW - 16
    if (innerW < 154)
        innerW := 166

    Gui, SSOKG2B:Add, Text, x8 y10 w%innerW% h20 +0x200, 교육청 선택
    Gui, SSOKG2B:Font, s8 Norm, Malgun Gothic

    offices := "교육청 선택||서울특별시교육청|부산광역시교육청|대구광역시교육청|인천광역시교육청|광주광역시교육청|대전광역시교육청|울산광역시교육청|세종특별자치시교육청|경기도교육청|강원특별자치도교육청|충청북도교육청|충청남도교육청|전북특별자치도교육청|전라남도교육청|전라남도·광주 통합|경상북도교육청|경상남도교육청|제주특별자치도교육청"
    Gui, SSOKG2B:Add, DropDownList, x8 y34 w%innerW% vSSOK_ExpenseG2BOffice gSSOK_Expense_G2B_OfficeChanged, %offices%

    Gui, SSOKG2B:Font, s7 Norm, Malgun Gothic
    Gui, SSOKG2B:Add, Text, x8 y65 w%innerW% h20 c555555, 선택하면 바로 나라장터가 열립니다.

    if (x = "" || y = "")
        Gui, SSOKG2B:Show, w%betaW% h92 Center, 교육청 선택
    else
        Gui, SSOKG2B:Show, x%x% y%y% w%betaW% h92, 교육청 선택

    WinSet, AlwaysOnTop, On, ahk_id %SSOK_ExpenseG2BHwnd%
}

SSOK_Expense_G2B_GetOfficeCode(name)
{
    ; 시도교육청 기관코드
    if (name = "서울특별시교육청")
        return "7010000"
    if (name = "부산광역시교육청")
        return "7150000"
    if (name = "대구광역시교육청")
        return "7240000"
    if (name = "인천광역시교육청")
        return "7310000"
    if (name = "광주광역시교육청")
        return "7380000"
    if (name = "대전광역시교육청")
        return "7430000"
    if (name = "울산광역시교육청")
        return "7480000"
    if (name = "세종특별자치시교육청")
        return "9300000"
    if (name = "경기도교육청")
        return "7530000"
    if (name = "강원특별자치도교육청")
        return "7801000"
    if (name = "충청북도교육청")
        return "8000000"
    if (name = "충청남도교육청")
        return "8140000"
    if (name = "전북특별자치도교육청")
        return "8321000"
    if (name = "전라남도교육청")
        return "8490000"
    if (name = "경상북도교육청")
        return "8750000"
    if (name = "경상남도교육청")
        return "9010000"
    if (name = "제주특별자치도교육청")
        return "9290000"
    return ""
}


; ============================================================================
; 법인카드내역비교 - 1차 기본 UI
; ① 법인카드사용부 Excel
; ② 월별 이용내역서 또는 승인내역 Excel
; 사용부와 월별 이용내역서 또는 승인내역 중 하나를 비교
; ============================================================================

SSOK_Expense_CardCompare_PasteUse:
    path := SSOK_Expense_GetCopiedFilePath()
    if (path = "")
    {
        MsgBox, 48, 법인카드내역비교, 탐색기에서 Excel 파일을 먼저 Ctrl+C로 복사한 뒤 다시 눌러 주세요.
        return
    }
    SSOK_CardCompareUsePath := path
    GuiControl, SSOKCardCompare:, SSOK_CardCompareUsePath, %path%
    Gosub, SSOK_Expense_CardCompare_UpdateStatus
return

SSOK_Expense_CardCompare_PasteStatement:
    path := SSOK_Expense_GetCopiedFilePath()
    if (path = "")
    {
        MsgBox, 48, 법인카드내역비교, 탐색기에서 Excel 파일을 먼저 Ctrl+C로 복사한 뒤 다시 눌러 주세요.
        return
    }
    SSOK_CardCompareStatementPath := path
    GuiControl, SSOKCardCompare:, SSOK_CardCompareStatementPath, %path%
    Gosub, SSOK_Expense_CardCompare_UpdateStatus
return

SSOK_Expense_CardCompare_BrowseUse:
    FileSelectFile, picked, 3,, 법인카드사용부 Excel 선택, Excel 파일 (*.xlsx; *.xls)
    if (ErrorLevel)
        return
    SSOK_CardCompareUsePath := picked
    GuiControl, SSOKCardCompare:, SSOK_CardCompareUsePath, %picked%
    Gosub, SSOK_Expense_CardCompare_UpdateStatus
return

SSOK_Expense_CardCompare_BrowseStatement:
    FileSelectFile, picked, 3,, 월별 이용내역서 또는 승인내역 Excel 선택, Excel 파일 (*.xlsx; *.xls)
    if (ErrorLevel)
        return
    SSOK_CardCompareStatementPath := picked
    GuiControl, SSOKCardCompare:, SSOK_CardCompareStatementPath, %picked%
    Gosub, SSOK_Expense_CardCompare_UpdateStatus
return

SSOK_Expense_CardCompare_UpdateStatus:
    Gui, SSOKCardCompare:Submit, NoHide

    if (FileExist(SSOK_CardCompareUsePath) && FileExist(SSOK_CardCompareStatementPath))
        status := "A/B 자료 입력 완료"
    else if (FileExist(SSOK_CardCompareUsePath))
        status := "A 자료 입력 완료"
    else if (FileExist(SSOK_CardCompareStatementPath))
        status := "B 자료 입력 완료"
    else
        status := ""

    GuiControl, SSOKCardCompare:, SSOK_CardCompareStatus, %status%
return


SSOK_Expense_CardCompare_Reset:
    SSOK_CardCompareUsePath := ""
    SSOK_CardCompareStatementPath := ""
    GuiControl, SSOKCardCompare:, SSOK_CardCompareUsePath, 법인카드사용부 Excel 파일을 여기에 놓아주세요
    GuiControl, SSOKCardCompare:, SSOK_CardCompareStatementPath, 월별 이용내역서 또는 승인내역 Excel 파일을 여기에 놓아주세요
    GuiControl, SSOKCardCompare:, SSOK_CardCompareStatus,
return

SSOK_Expense_CardCompare_Check:
    Gui, SSOKCardCompare:Submit, NoHide

    if (!FileExist(SSOK_CardCompareUsePath))
    {
        MsgBox, 48, 법인카드내역비교, 법인카드사용부 Excel을 선택해 주세요.
        return
    }

    if (!FileExist(SSOK_CardCompareStatementPath))
    {
        MsgBox, 48, 법인카드내역비교, 월별 이용내역서 또는 승인내역 Excel을 선택해 주세요.
        return
    }

    GuiControl, SSOKCardCompare:, SSOK_CardCompareStatus, 비교 작업중입니다. 잠시만 기다려 주세요.

    if !SSOK_Expense_CardCompare_Run(SSOK_CardCompareUsePath, SSOK_CardCompareStatementPath, outputPath, report, errMsg)
    {
        GuiControl, SSOKCardCompare:, SSOK_CardCompareStatus, 비교 실패
        MsgBox, 48, 법인카드내역비교, %errMsg%
        return
    }

    GuiControl, SSOKCardCompare:, SSOK_CardCompareStatus, 비교 완료 - 결과 Excel을 열었습니다.
    Run, %outputPath%,, UseErrorLevel
return

SSOKCardCompareGuiDropFiles:
    ; 탐색기에서 Excel 파일을 GUI/입력칸으로 끌어 놓으면 자동 등록
    SSOK_Expense_CardCompare_HandleDrop(A_GuiEvent, A_GuiControl)
return

SSOKCardCompareGuiClose:
SSOKCardCompareGuiEscape:
    Gui, SSOKCardCompare:Destroy
return

SSOKCardCompareOpenKEdufine:
    Run, https://sje.eduptl.kr/bpm_lgn_lg00_001.do?noEpSession
return

SSOKCardCompareOpenNHBizCard:
    Run, https://nhbizcard.nonghyup.com/icpm01.menu
return

SSOK_Expense_CardCompare_Show()
{
    global SSOK_CardCompareUsePath, SSOK_CardCompareStatementPath
    global SSOK_CardCompareStatus

    Gui, SSOKCardCompare:Destroy
    Gui, SSOKCardCompare:New, +ToolWindow, 업무용도구 - 법인카드내역비교
    Gui, SSOKCardCompare:Margin, 20, 18
    Gui, SSOKCardCompare:Color, F7FBFF

    Gui, SSOKCardCompare:Font, s13 Bold, Malgun Gothic
    Gui, SSOKCardCompare:Add, Text, x20 y16 w760 h30 c005BAC, 업무용도구 - 법인카드내역비교

    Gui, SSOKCardCompare:Font, s10 Bold, Malgun Gothic
    useDisplay := FileExist(SSOK_CardCompareUsePath) ? SSOK_CardCompareUsePath : "법인카드사용부 Excel 파일을 여기에 놓아주세요"
    Gui, SSOKCardCompare:Add, Text, x20 y58 w760 h84 +Border Center 0x200 vSSOK_CardCompareUsePath c555555, %useDisplay%

    Gui, SSOKCardCompare:Font, s9 Norm, Malgun Gothic
    Gui, SSOKCardCompare:Add, Text, x20 y154 w650 h24 c555555, 자료출처: 학교회계-지출관리-기타관리-법인카드사용부
    Gui, SSOKCardCompare:Font, s9 Underline, Malgun Gothic
    Gui, SSOKCardCompare:Add, Text, x690 yp w90 h24 +0x200 c0066CC gSSOKCardCompareOpenKEdufine, 바로가기

    Gui, SSOKCardCompare:Font, s10 Bold, Malgun Gothic
    statementDisplay := FileExist(SSOK_CardCompareStatementPath) ? SSOK_CardCompareStatementPath : "월별 이용내역서 또는 승인내역 Excel 파일을 여기에 놓아주세요"
    Gui, SSOKCardCompare:Add, Text, x20 y190 w760 h84 +Border Center 0x200 vSSOK_CardCompareStatementPath c555555, %statementDisplay%

    Gui, SSOKCardCompare:Font, s9 Norm, Malgun Gothic
    Gui, SSOKCardCompare:Add, Text, x20 y286 w650 h24 c555555, 자료출처: 농협 인터넷뱅킹 - 월별 이용내역서 또는 승인내역 엑셀 다운로드
    Gui, SSOKCardCompare:Font, s9 Underline, Malgun Gothic
    Gui, SSOKCardCompare:Add, Text, x690 yp w90 h24 +0x200 c0066CC gSSOKCardCompareOpenNHBizCard, 바로가기

    Gui, SSOKCardCompare:Add, Text, x20 y318 w760 h1 Hidden vSSOK_CardCompareStatus,

    Gui, SSOKCardCompare:Font, s9 Norm, Malgun Gothic
    Gui, SSOKCardCompare:Add, Button, x20 y334 w150 h38 gSSOK_Expense_CardCompare_Reset, 초기화
    Gui, SSOKCardCompare:Add, Button, x184 yp w150 h38 gSSOK_Expense_CardCompare_Check Default, 작업실행

    Gui, SSOKCardCompare:Show, w800 h392 Center, 업무용도구 - 법인카드내역비교
}

; ============================================================================
; 법인카드내역비교 - 실제 비교 처리
; - 원본 Excel 2개는 읽기 전용으로 열며 절대 수정하지 않습니다.
; - 사용부: 원인행위일자 + 총사용금액(없으면 원인행위금액)
; - 카드내역: 이용일자 + 이용카드 + 이용가맹점 + 청구원금
; - 1:1 금액 일치 -> 근접일자(±3일) -> 동일업체 합산 -> 동일카드/일자 합산
; - 남은 동일일자 1:1은 "금액 상이", 나머지는 "한쪽만 있음"으로 표시
; ============================================================================

SSOK_Expense_CardCompare_Run(usePath, statementPath, ByRef outputPath, ByRef report, ByRef errMsg)
{
    outputPath := ""
    report := ""
    errMsg := ""

    xl := ""
    wbUse := ""
    wbStatement := ""
    wbOut := ""
    wsResult := ""
    wsDaily := ""
    stage := "Excel 실행"

    try
    {
        stage := "Excel 실행"
        xl := ComObjCreate("Excel.Application")
        xl.Visible := false
        xl.DisplayAlerts := false
        xl.EnableEvents := false
        xl.AskToUpdateLinks := false
        try xl.ScreenUpdating := false
        try xl.DisplayStatusBar := false
        try xl.Calculation := -4135  ; xlCalculationManual
        try xl.AutomationSecurity := 3

        stage := "법인카드사용부 열기"
        wbUse := xl.Workbooks.Open(usePath, 0, true)

        stage := "카드내역 열기"
        wbStatement := xl.Workbooks.Open(statementPath, 0, true)

        stage := "법인카드사용부 읽기"
        if !SSOK_Expense_CardCompare_ReadUseBook(wbUse, useRows, useErr)
        {
            errMsg := "법인카드사용부를 읽지 못했습니다.`n`n" . useErr
            return false
        }

        stage := "카드내역 읽기"
        if !SSOK_Expense_CardCompare_ReadStatementBook(wbStatement, statementRows, statementErr)
        {
            errMsg := "카드내역를 읽지 못했습니다.`n`n" . statementErr
            return false
        }

        stage := "내역 비교"
        SSOK_Expense_CardCompare_SortUseRows(useRows)
        results := SSOK_Expense_CardCompare_Match(useRows, statementRows)

        useTotal := 0
        for _, row in useRows
            useTotal += row.amount

        statementTotal := 0
        for _, row in statementRows
            statementTotal += row.amount

        mismatchCount := 0
        groupCount := 0
        nearDateCount := 0

        for _, row in results
        {
            if (row.status != "일치")
                mismatchCount++

            if InStr(row.matchType, "합산")
                groupCount++

            if (row.dateDiff > 0 && row.status = "일치")
                nearDateCount++
        }

        outputPath := SSOK_Expense_CardCompare_BuildOutputPath(usePath, useRows)

        ; Excel 환경별 기본 시트 수 설정의 영향을 받지 않도록
        ; 인수 없는 Workbooks.Add()로 새 통합문서를 만듭니다.
        stage := "결과 통합문서 만들기"
        wbOut := xl.Workbooks.Add()

        stage := "결과 시트 준비"
        wsResult := wbOut.Worksheets(1)
        wsResult.Name := "비교결과"

        if (wbOut.Worksheets.Count >= 2)
        {
            wsDaily := wbOut.Worksheets(2)
            wsDaily.Name := "일자별요약"
        }
        else
        {
            wsDaily := wbOut.Worksheets.Add()
            wsDaily.Name := "일자별요약"
        }

        ; Excel 설정에 따라 기본 시트가 3개 이상 만들어지는 경우
        ; 비교결과/일자별요약 이외 시트만 제거합니다.
        while (wbOut.Worksheets.Count > 2)
        {
            extraSheet := wbOut.Worksheets(wbOut.Worksheets.Count)
            extraSheet.Delete()
        }

        global SSOK_CardCompareWriteStage
        SSOK_CardCompareWriteStage := ""

        stage := "비교결과 시트 작성"
        SSOK_Expense_CardCompare_WriteResultSheet(wsResult, results
            , useTotal, statementTotal, groupCount, nearDateCount, mismatchCount)

        SSOK_CardCompareWriteStage := ""
        stage := "일자별요약 시트 작성"
        SSOK_Expense_CardCompare_WriteDailySheet(wsDaily, results
            , useTotal, statementTotal, mismatchCount)

        SSOK_CardCompareWriteStage := ""

        stage := "결과 Excel 저장"
        ; 51 = xlOpenXMLWorkbook (.xlsx)
        wbOut.SaveAs(outputPath, 51)

        stage := "완료"
        report := "비교가 완료되었습니다."
        report .= "`n`n사용부: " . useRows.Length() . "건 / " . SSOK_Expense_CardCompare_FormatMoney(useTotal) . "원"
        report .= "`n카드내역: " . statementRows.Length() . "건 / " . SSOK_Expense_CardCompare_FormatMoney(statementTotal) . "원"
        report .= "`n합산으로 맞춘 사용부 항목: " . groupCount . "건"
        report .= "`n근접일자로 맞춘 항목: " . nearDateCount . "건"
        report .= "`n확인 필요한 항목: " . mismatchCount . "건"
        report .= "`n`n결과파일:`n" . outputPath

        return true
    }
    catch e
    {
        errMsg := "비교 중 오류가 발생했습니다."
        errMsg .= "`n`n오류 단계: " . stage

        global SSOK_CardCompareWriteStage
        if (SSOK_CardCompareWriteStage != "")
            errMsg .= "`n세부 단계: " . SSOK_CardCompareWriteStage

        errMsg .= "`n`n" . e.Message
        return false
    }
    finally
    {
        try
        {
            if IsObject(wbOut)
                wbOut.Close(false)
        }

        try
        {
            if IsObject(wbUse)
                wbUse.Close(false)
        }

        try
        {
            if IsObject(wbStatement)
                wbStatement.Close(false)
        }

        try
        {
            if IsObject(xl)
                xl.Quit()
        }

        wsResult := ""
        wsDaily := ""
        wbOut := ""
        wbUse := ""
        wbStatement := ""
        xl := ""
    }
}

SSOK_Expense_CardCompare_ReadUseBook(wb, ByRef rows, ByRef errMsg)
{
    rows := []
    errMsg := ""

    Loop, % wb.Worksheets.Count
    {
        ws := wb.Worksheets(A_Index)

        if !SSOK_Expense_CardCompare_FindUseColumns(ws, headerRow, cols)
            continue

        used := ws.UsedRange
        lastRow := used.Row + used.Rows.Count - 1

        Loop, % lastRow - headerRow
        {
            r := headerRow + A_Index
            requestVal := SSOK_Expense_CardCompare_CellText(ws.Cells(r, cols.request))
            title := SSOK_Expense_CardCompare_CellText(ws.Cells(r, cols.title))

            if (requestVal = "합계" || title = "합계")
                continue

            dateKey := SSOK_Expense_CardCompare_DateKey(ws.Cells(r, cols.date).Value2)
            if (dateKey = "")
                continue

            amount := SSOK_Expense_CardCompare_Amount(ws.Cells(r, cols.amount).Value2)
            if (amount = "")
                continue

            if (amount = 0)
                continue

            rows.Push({date:dateKey
                , request:requestVal
                , title:title
                , causeNo:(cols.causeNo ? SSOK_Expense_CardCompare_CellText(ws.Cells(r, cols.causeNo)) : "")
                , amount:amount})
        }

        if (rows.Length())
            return true
    }

    errMsg := "열 제목 '원인행위일자', '제목', '총사용금액'을 찾지 못했거나 비교할 데이터가 없습니다."
    return false
}

SSOK_Expense_CardCompare_ReadStatementBook(wb, ByRef rows, ByRef errMsg)
{
    rows := []
    errMsg := ""

    Loop, % wb.Worksheets.Count
    {
        ws := wb.Worksheets(A_Index)

        if !SSOK_Expense_CardCompare_FindStatementColumns(ws, headerRow, cols)
            continue

        used := ws.UsedRange
        lastRow := used.Row + used.Rows.Count - 1

        Loop, % lastRow - headerRow
        {
            r := headerRow + A_Index

            dateKey := SSOK_Expense_CardCompare_DateKey(ws.Cells(r, cols.date).Value2)
            if (dateKey = "")
                continue

            amount := SSOK_Expense_CardCompare_Amount(ws.Cells(r, cols.amount).Value2)
            if (amount = "")
                continue

            ; 승인내역은 취소금액을 차감하여 실제 이용금액으로 비교합니다.
            ; 취소금액 없이 전체 취소 표시만 있는 거래는 제외합니다.
            if (cols.cancelAmount)
            {
                canceled := SSOK_Expense_CardCompare_Amount(ws.Cells(r, cols.cancelAmount).Value2)
                if (canceled != "" && canceled != 0 && amount > 0)
                    amount -= Abs(canceled)
            }
            if (cols.cancelStatus)
            {
                cancelStatus := SSOK_Expense_CardCompare_HeaderKey(SSOK_Expense_CardCompare_CellText(ws.Cells(r, cols.cancelStatus)))
                if ((cancelStatus = "Y" || cancelStatus = "취소" || cancelStatus = "전체취소" || cancelStatus = "전액취소") && (!cols.cancelAmount || canceled = "" || canceled = 0))
                    continue
            }
            if (amount = 0)
                continue

            merchant := SSOK_Expense_CardCompare_CellText(ws.Cells(r, cols.merchant))
            card := SSOK_Expense_CardCompare_CellText(ws.Cells(r, cols.card))

            rows.Push({date:dateKey
                , card:card
                , merchant:merchant
                , merchantKey:SSOK_Expense_CardCompare_NormalizeMerchant(merchant)
                , amount:amount
                , used:false})
        }

        if (rows.Length())
            return true
    }

    errMsg := "월별 이용내역서(이용일자/이용카드/이용가맹점/청구원금) 또는 승인내역(이용일시/이용카드/가맹점명/이용금액) 형식을 확인해 주세요. 비교할 데이터가 없을 수도 있습니다."
    return false
}

SSOK_Expense_CardCompare_FindUseColumns(ws, ByRef headerRow, ByRef cols)
{
    cols := {date:0, title:0, amount:0, request:0, causeNo:0}
    used := ws.UsedRange

    firstRow := used.Row
    firstCol := used.Column
    maxRows := used.Rows.Count
    maxCols := used.Columns.Count

    if (maxRows > 80)
        maxRows := 80
    if (maxCols > 40)
        maxCols := 40

    Loop, %maxRows%
    {
        r := firstRow + A_Index - 1
        temp := {date:0, title:0, amount:0, fallbackAmount:0, request:0, causeNo:0}

        Loop, %maxCols%
        {
            c := firstCol + A_Index - 1
            key := SSOK_Expense_CardCompare_HeaderKey(SSOK_Expense_CardCompare_CellText(ws.Cells(r, c)))

            if (key = "원인행위일자")
                temp.date := c
            else if (key = "제목")
                temp.title := c
            else if (key = "총사용금액")
                temp.amount := c
            else if (key = "원인행위금액")
                temp.fallbackAmount := c
            else if (key = "신청번호")
                temp.request := c
            else if (key = "원인행위번호")
                temp.causeNo := c
        }

        if (!temp.amount)
            temp.amount := temp.fallbackAmount

        if (temp.date && temp.title && temp.amount)
        {
            headerRow := r
            cols := temp
            return true
        }
    }

    return false
}

SSOK_Expense_CardCompare_FindStatementColumns(ws, ByRef headerRow, ByRef cols)
{
    cols := {date:0, card:0, merchant:0, amount:0, cancelAmount:0, cancelStatus:0}
    used := ws.UsedRange

    firstRow := used.Row
    firstCol := used.Column
    maxRows := used.Rows.Count
    maxCols := used.Columns.Count

    if (maxRows > 100)
        maxRows := 100
    if (maxCols > 50)
        maxCols := 50

    Loop, %maxRows%
    {
        r := firstRow + A_Index - 1
        temp := {date:0, card:0, merchant:0, amount:0, cancelAmount:0, cancelStatus:0}

        Loop, %maxCols%
        {
            c := firstCol + A_Index - 1
            key := SSOK_Expense_CardCompare_HeaderKey(SSOK_Expense_CardCompare_CellText(ws.Cells(r, c)))

            if (key = "이용일자" || key = "이용일시" || key = "승인일자" || key = "승인일시")
                temp.date := c
            else if (key = "이용카드" || key = "카드번호")
                temp.card := c
            else if (InStr(key, "이용가맹점") || key = "가맹점명")
                temp.merchant := c
            else if (key = "청구원금" || key = "이용금액(원)" || key = "이용금액" || key = "승인금액" || key = "승인금액(원)")
                temp.amount := c
            else if (key = "취소금액" || key = "취소금액(원)")
                temp.cancelAmount := c
            else if (key = "취소여부")
                temp.cancelStatus := c
        }

        if (temp.date && temp.card && temp.merchant && temp.amount)
        {
            headerRow := r
            cols := temp
            return true
        }
    }

    return false
}

SSOK_Expense_CardCompare_Match(useRows, statementRows)
{
    results := []
    unmatchedUse := []

    for _, useRow in useRows
    {
        idx := SSOK_Expense_CardCompare_FindSingle(statementRows, useRow.amount, useRow.date, 0)
        if (idx)
        {
            ids := [idx]
            results.Push(SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, "1:1 일치"))
            continue
        }

        idx := SSOK_Expense_CardCompare_FindSingle(statementRows, useRow.amount, useRow.date, 3)
        if (idx)
        {
            ids := [idx]
            results.Push(SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, "1:1 일치(근접일자)"))
            continue
        }

        ids := SSOK_Expense_CardCompare_FindGroup(statementRows, useRow.date, useRow.amount, "merchant", 0)
        if IsObject(ids)
        {
            results.Push(SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, "합산 일치(동일업체)"))
            continue
        }

        ids := SSOK_Expense_CardCompare_FindGroup(statementRows, useRow.date, useRow.amount, "card", 0)
        if IsObject(ids)
        {
            results.Push(SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, "합산 일치(동일카드/일자)"))
            continue
        }

        ; 사용자가 요청한 "비슷한 결재일" 합산:
        ; 같은 업체/카드의 카드내역 건들이 ±3일 안에 있고 합계가 사용부 금액과 같으면 일치 처리
        ids := SSOK_Expense_CardCompare_FindGroup(statementRows, useRow.date, useRow.amount, "merchant", 3)
        if IsObject(ids)
        {
            results.Push(SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, "합산 일치(동일업체/근접일자)"))
            continue
        }

        ids := SSOK_Expense_CardCompare_FindGroup(statementRows, useRow.date, useRow.amount, "card", 3)
        if IsObject(ids)
        {
            results.Push(SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, "합산 일치(동일카드/근접일자)"))
            continue
        }

        unmatchedUse.Push(useRow)
    }

    ; 같은 날짜에 양쪽에서 딱 1건씩 남으면 금액 상이로 직접 비교
    handled := {}

    for ui, useRow in unmatchedUse
    {
        useSameDateCount := 0
        for _, otherUse in unmatchedUse
        {
            if (otherUse.date = useRow.date)
                useSameDateCount++
        }

        statementIdx := 0
        statementSameDateCount := 0

        for si, statementRow in statementRows
        {
            if (!statementRow.used && statementRow.date = useRow.date)
            {
                statementSameDateCount++
                statementIdx := si
            }
        }

        if (useSameDateCount = 1 && statementSameDateCount = 1)
        {
            ids := [statementIdx]
            row := SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, "같은 일자 확인")
            row.status := "금액 상이"
            row.note := "같은 일자에 양쪽 1건씩 남아 금액 비교"
            results.Push(row)
            handled[ui] := true
        }
    }

    for ui, useRow in unmatchedUse
    {
        if (handled.HasKey(ui))
            continue

        results.Push({status:"사용부만 있음"
            , useDate:useRow.date
            , title:useRow.title
            , useAmount:useRow.amount
            , matchType:"미매칭"
            , statementDate:""
            , card:""
            , merchant:""
            , statementAmount:""
            , diff:useRow.amount
            , note:"카드내역에서 대응 금액을 찾지 못함"
            , dateDiff:0})
    }

    for _, statementRow in statementRows
    {
        if (statementRow.used)
            continue

        results.Push({status:"카드내역만 있음"
            , useDate:""
            , title:""
            , useAmount:""
            , matchType:"미매칭"
            , statementDate:statementRow.date
            , card:statementRow.card
            , merchant:statementRow.merchant
            , statementAmount:statementRow.amount
            , diff:0 - statementRow.amount
            , note:"법인카드사용부에서 대응 금액을 찾지 못함"
            , dateDiff:0})
    }

    SSOK_Expense_CardCompare_SortResults(results)
    return results
}

SSOK_Expense_CardCompare_FindSingle(statementRows, targetAmount, targetDate, maxDays)
{
    bestIdx := 0
    bestDiff := 999999

    for idx, row in statementRows
    {
        if (row.used || row.amount != targetAmount)
            continue

        diff := SSOK_Expense_CardCompare_DateDiff(row.date, targetDate)

        if (diff > maxDays)
            continue

        if (diff < bestDiff)
        {
            bestDiff := diff
            bestIdx := idx
        }
    }

    return bestIdx
}

SSOK_Expense_CardCompare_FindGroup(statementRows, targetDate, targetAmount, mode, maxDays := 0)
{
    groups := {}
    for idx, row in statementRows
    {
        if (row.used || SSOK_Expense_CardCompare_DateDiff(row.date, targetDate) > maxDays)
            continue
        key := (mode = "merchant" ? row.merchantKey : row.card)
        if (key = "")
            continue
        if !groups.HasKey(key)
            groups[key] := []
        groups[key].Push(idx)
    }

    found := ""
    for _, candidates in groups
    {
        if (candidates.Length() < 2)
            continue
        ; 18건까지 부분합을 찾고, 가능한 조합이 둘 이상이면 자동 확정하지 않습니다.
        if (candidates.Length() > 18)
            continue
        state := {count:0, ids:""}
        SSOK_Expense_CardCompare_SearchSubset(statementRows, candidates, 1, targetAmount, [], state)
        if (state.count > 1)
            return ""
        if (state.count = 1)
        {
            if IsObject(found)
                return ""
            found := state.ids
        }
    }
    return found
}

SSOK_Expense_CardCompare_SearchSubset(rows, candidates, pos, remaining, selected, ByRef state)
{
    if (state.count > 1)
        return
    if (remaining = 0 && selected.Length() >= 2)
    {
        state.count++
        state.ids := selected.Clone()
        return
    }
    if (pos > candidates.Length())
        return
    idx := candidates[pos]
    selected.Push(idx)
    SSOK_Expense_CardCompare_SearchSubset(rows, candidates, pos + 1, remaining - rows[idx].amount, selected, state)
    selected.Pop()
    SSOK_Expense_CardCompare_SearchSubset(rows, candidates, pos + 1, remaining, selected, state)
}
SSOK_Expense_CardCompare_MakeMatch(useRow, statementRows, ids, matchType)
{
    total := 0
    maxDateDiff := 0
    dates := []
    cards := []
    merchants := []

    for _, idx in ids
    {
        row := statementRows[idx]
        statementRows[idx].used := true

        total += row.amount

        d := SSOK_Expense_CardCompare_DateDiff(useRow.date, row.date)
        if (d > maxDateDiff)
            maxDateDiff := d

        SSOK_Expense_CardCompare_ArrayPushUnique(dates, row.date)
        SSOK_Expense_CardCompare_ArrayPushUnique(cards, row.card)
        SSOK_Expense_CardCompare_ArrayPushUnique(merchants, row.merchant)
    }

    note := ""

    if (ids.Length() > 1)
        note := "카드내역 " . ids.Length() . "건 합산"

    if (maxDateDiff > 0)
    {
        if (note != "")
            note .= " / "

        note .= "이용일자 " . maxDateDiff . "일 차이"
    }

    return {status:(useRow.amount = total ? "일치" : "금액 상이")
        , useDate:useRow.date
        , title:useRow.title
        , useAmount:useRow.amount
        , matchType:matchType
        , statementDate:SSOK_Expense_CardCompare_Join(dates, " / ")
        , card:SSOK_Expense_CardCompare_Join(cards, " / ")
        , merchant:SSOK_Expense_CardCompare_Join(merchants, " / ")
        , statementAmount:total
        , diff:useRow.amount - total
        , note:note
        , dateDiff:maxDateDiff}
}

SSOK_Expense_CardCompare_WriteResultSheet(ws, results, useTotal, statementTotal, groupCount, nearDateCount, mismatchCount)
{
    global SSOK_CardCompareWriteStage

    headers := ["상태","사용부일자","제목","사용부금액","매칭유형","카드내역일자","이용카드","이용가맹점","카드내역금액","차액","비고"]

    ; --------------------------------------------------------
    ; 핵심 데이터 쓰기
    ; Excel COM 호환성을 위해 문자열/숫자 모두 Value2만 사용합니다.
    ; --------------------------------------------------------
    SSOK_CardCompareWriteStage := "제목 입력"
    ws.Cells(1,1).Value2 := "법인카드 사용부 - 카드내역 비교"

    SSOK_CardCompareWriteStage := "요약값 입력"
    ws.Cells(3,1).Value2 := "사용부 총액"
    ws.Cells(3,2).Value2 := useTotal
    ws.Cells(3,3).Value2 := "카드내역 총액"
    ws.Cells(3,4).Value2 := statementTotal
    ws.Cells(3,5).Value2 := "총액 차이"
    ws.Cells(3,6).Value2 := useTotal - statementTotal
    ws.Cells(3,7).Value2 := "합산매칭"
    ws.Cells(3,8).Value2 := groupCount
    ws.Cells(3,9).Value2 := "근접일자"
    ws.Cells(3,10).Value2 := nearDateCount
    ws.Cells(3,11).Value2 := "확인필요"
    ws.Cells(3,12).Value2 := mismatchCount

    SSOK_CardCompareWriteStage := "열 제목 입력"
    for c, header in headers
        ws.Cells(6,c).Value2 := header

    r := 7

    for _, row in results
    {
        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 상태"
        ws.Cells(r,1).Value2 := row.status

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 사용부일자"
        ws.Cells(r,2).Value2 := SSOK_Expense_CardCompare_DateDisplay(row.useDate)

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 제목"
        ws.Cells(r,3).Value2 := row.title . ""

        if (row.useAmount != "")
        {
            SSOK_CardCompareWriteStage := "비교결과 " . r . "행 사용부금액"
            ws.Cells(r,4).Value2 := row.useAmount
        }

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 매칭유형"
        ws.Cells(r,5).Value2 := row.matchType . ""

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 카드내역일자"
        if (InStr(row.statementDate, " / "))
            ws.Cells(r,6).Value2 := SSOK_Expense_CardCompare_DateListDisplay(row.statementDate)
        else
            ws.Cells(r,6).Value2 := SSOK_Expense_CardCompare_DateDisplay(row.statementDate)

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 이용카드"
        ws.Cells(r,7).Value2 := row.card . ""

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 이용가맹점"
        ws.Cells(r,8).Value2 := row.merchant . ""

        if (row.statementAmount != "")
        {
            SSOK_CardCompareWriteStage := "비교결과 " . r . "행 카드내역금액"
            ws.Cells(r,9).Value2 := row.statementAmount
        }

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 차액"
        ws.Cells(r,10).Value2 := row.diff

        SSOK_CardCompareWriteStage := "비교결과 " . r . "행 비고"
        ws.Cells(r,11).Value2 := row.note . ""

        r++
    }

    lastRow := r - 1

    ; --------------------------------------------------------
    ; 서식은 핵심 기능이 아니므로 Excel 버전/환경에 따라 실패해도 무시
    ; --------------------------------------------------------
    SSOK_CardCompareWriteStage := "비교결과 서식"

    try ws.Range("A1:K1").Merge()
    try ws.Range("A1:K1").Interior.ColorIndex := 23
    try ws.Range("A1:K1").Font.ColorIndex := 2
    try ws.Range("A1:K1").Font.Bold := true
    try ws.Range("A1:K1").Font.Size := 14
    try ws.Range("A1:K1").HorizontalAlignment := -4108
    try ws.Rows(1).RowHeight := 27

    try ws.Range("A3:L3").Interior.ColorIndex := 36
    try ws.Range("A3:L3").Font.Bold := true
    try ws.Range("B3").NumberFormat := "#,##0"
    try ws.Range("D3").NumberFormat := "#,##0"
    try ws.Range("F3").NumberFormat := "#,##0"

    try ws.Range("A6:K6").Interior.ColorIndex := 23
    try ws.Range("A6:K6").Font.ColorIndex := 2
    try ws.Range("A6:K6").Font.Bold := true
    try ws.Range("A6:K6").HorizontalAlignment := -4108

    if (lastRow >= 7)
    {
        try ws.Range("D7:D" . lastRow).NumberFormat := "#,##0"
        try ws.Range("I7:J" . lastRow).NumberFormat := "#,##0"
        try ws.Range("A6:K" . lastRow).Borders.LineStyle := 1
        try ws.Range("A6:K" . lastRow).VerticalAlignment := -4108
        try ws.Range("C7:C" . lastRow).WrapText := true
        try ws.Range("H7:H" . lastRow).WrapText := true
        try ws.Range("K7:K" . lastRow).WrapText := true

        for rr, row in results
        {
            excelRow := rr + 6
            if (row.status != "일치")
                try ws.Range("A" . excelRow . ":K" . excelRow).Interior.ColorIndex := 38
        }

        try ws.Range("A6:K" . lastRow).AutoFilter()
    }

    try ws.Columns("A").ColumnWidth := 15
    try ws.Columns("B").ColumnWidth := 13
    try ws.Columns("C").ColumnWidth := 45
    try ws.Columns("D").ColumnWidth := 14
    try ws.Columns("E").ColumnWidth := 22
    try ws.Columns("F").ColumnWidth := 18
    try ws.Columns("G").ColumnWidth := 12
    try ws.Columns("H").ColumnWidth := 32
    try ws.Columns("I").ColumnWidth := 14
    try ws.Columns("J").ColumnWidth := 14
    try ws.Columns("K").ColumnWidth := 28

    SSOK_CardCompareWriteStage := ""
}

SSOK_Expense_CardCompare_WriteDailySheet(ws, results, useTotal, statementTotal, mismatchCount)
{
    global SSOK_CardCompareWriteStage

    daily := {}

    for _, row in results
    {
        if (row.useDate != "")
            key := row.useDate
        else
            key := SSOK_Expense_CardCompare_FirstDateKey(row.statementDate)

        if (key = "")
            continue

        if !daily.HasKey(key)
            daily[key] := {useAmount:0, statementAmount:0, issues:0, dateDiff:0}

        item := daily[key]

        if (row.useAmount != "")
            item.useAmount += row.useAmount

        if (row.statementAmount != "")
            item.statementAmount += row.statementAmount

        if (row.status != "일치")
            item.issues++

        if (row.dateDiff > 0)
            item.dateDiff++

        daily[key] := item
    }

    SSOK_CardCompareWriteStage := "일자별요약 제목 입력"
    ws.Cells(1,1).Value2 := "일자별 법인카드 비교 요약"

    SSOK_CardCompareWriteStage := "일자별요약 총액 입력"
    ws.Cells(3,1).Value2 := "사용부 총액"
    ws.Cells(3,2).Value2 := useTotal
    ws.Cells(3,3).Value2 := "카드내역 총액"
    ws.Cells(3,4).Value2 := statementTotal
    ws.Cells(3,5).Value2 := "총액 차이"
    ws.Cells(3,6).Value2 := useTotal - statementTotal

    headers := ["기준일","사용부 합계","매칭 카드내역 합계","차액","상태","일자차이 건수"]

    SSOK_CardCompareWriteStage := "일자별요약 열 제목 입력"
    for c, header in headers
        ws.Cells(6,c).Value2 := header

    keyText := ""
    for key, _ in daily
        keyText .= key . "`n"

    Sort, keyText

    r := 7

    Loop, Parse, keyText, `n, `r
    {
        key := Trim(A_LoopField)
        if (key = "")
            continue

        item := daily[key]
        diff := item.useAmount - item.statementAmount
        status := (diff = 0 && item.issues = 0) ? "일치" : "확인필요"

        SSOK_CardCompareWriteStage := "일자별요약 " . r . "행"
        ws.Cells(r,1).Value2 := SSOK_Expense_CardCompare_DateDisplay(key)
        ws.Cells(r,2).Value2 := item.useAmount
        ws.Cells(r,3).Value2 := item.statementAmount
        ws.Cells(r,4).Value2 := diff
        ws.Cells(r,5).Value2 := status
        ws.Cells(r,6).Value2 := item.dateDiff

        r++
    }

    lastRow := r - 1

    SSOK_CardCompareWriteStage := "일자별요약 서식"

    try ws.Range("A1:F1").Merge()
    try ws.Range("A1:F1").Interior.ColorIndex := 23
    try ws.Range("A1:F1").Font.ColorIndex := 2
    try ws.Range("A1:F1").Font.Bold := true
    try ws.Range("A1:F1").Font.Size := 14
    try ws.Range("A1:F1").HorizontalAlignment := -4108

    try ws.Range("A3:F3").Interior.ColorIndex := 36
    try ws.Range("A3:F3").Font.Bold := true
    try ws.Range("B3").NumberFormat := "#,##0"
    try ws.Range("D3").NumberFormat := "#,##0"
    try ws.Range("F3").NumberFormat := "#,##0"

    try ws.Range("A6:F6").Interior.ColorIndex := 23
    try ws.Range("A6:F6").Font.ColorIndex := 2
    try ws.Range("A6:F6").Font.Bold := true
    try ws.Range("A6:F6").HorizontalAlignment := -4108

    if (lastRow >= 7)
    {
        try ws.Range("B7:D" . lastRow).NumberFormat := "#,##0"
        try ws.Range("A6:F" . lastRow).Borders.LineStyle := 1
        try ws.Range("A6:F" . lastRow).VerticalAlignment := -4108

        ; 확인필요 행만 색상 표시
        rr := 7
        Loop, Parse, keyText, `n, `r
        {
            key := Trim(A_LoopField)
            if (key = "")
                continue

            item := daily[key]
            diff := item.useAmount - item.statementAmount
            status := (diff = 0 && item.issues = 0) ? "일치" : "확인필요"

            if (status != "일치")
                try ws.Range("A" . rr . ":F" . rr).Interior.ColorIndex := 38

            rr++
        }

        try ws.Range("A6:F" . lastRow).AutoFilter()
    }

    try ws.Columns("A").ColumnWidth := 14
    try ws.Columns("B").ColumnWidth := 18
    try ws.Columns("C").ColumnWidth := 18
    try ws.Columns("D").ColumnWidth := 18
    try ws.Columns("E").ColumnWidth := 14
    try ws.Columns("F").ColumnWidth := 16

    SSOK_CardCompareWriteStage := ""
}

SSOK_Expense_CardCompare_BuildOutputPath(usePath, useRows := "")
{
    SplitPath, usePath,, dir

    latestYM := ""

    if IsObject(useRows)
    {
        for _, row in useRows
        {
            ym := SubStr(row.date, 1, 6)

            if (StrLen(ym) = 6 && ym > latestYM)
                latestYM := ym
        }
    }

    if (latestYM != "")
    {
        monthNum := SubStr(latestYM, 5, 2) + 0
        return dir . "\법인카드 사용내역 비교(" . monthNum . "월).xlsx"
    }

    return dir . "\법인카드 사용내역 비교.xlsx"
}

SSOK_Expense_CardCompare_SortUseRows(ByRef rows)
{
    n := rows.Length()

    if (n < 2)
        return

    Loop, % n - 1
    {
        i := A_Index
        minIndex := i

        Loop, % n - i
        {
            j := i + A_Index

            if (rows[j].date < rows[minIndex].date)
                minIndex := j
            else if (rows[j].date = rows[minIndex].date && rows[j].amount < rows[minIndex].amount)
                minIndex := j
        }

        if (minIndex != i)
        {
            temp := rows[i]
            rows[i] := rows[minIndex]
            rows[minIndex] := temp
        }
    }
}

SSOK_Expense_CardCompare_SortResults(ByRef rows)
{
    n := rows.Length()

    if (n < 2)
        return

    Loop, % n - 1
    {
        i := A_Index
        minIndex := i

        Loop, % n - i
        {
            j := i + A_Index

            d1 := (rows[j].useDate != "") ? rows[j].useDate : SSOK_Expense_CardCompare_FirstDateKey(rows[j].statementDate)
            d2 := (rows[minIndex].useDate != "") ? rows[minIndex].useDate : SSOK_Expense_CardCompare_FirstDateKey(rows[minIndex].statementDate)

            if (d1 < d2)
                minIndex := j
        }

        if (minIndex != i)
        {
            temp := rows[i]
            rows[i] := rows[minIndex]
            rows[minIndex] := temp
        }
    }
}

SSOK_Expense_CardCompare_DateKey(value)
{
    s := Trim(value . "")

    if (s = "")
        return ""

    ; Excel serial date
    if RegExMatch(s, "^\d+(?:\.\d+)?$") && (s + 0) > 20000 && (s + 0) < 80000
    {
        days := Floor(s + 0)
        stamp := "18991230000000"
        EnvAdd, stamp, %days%, Days
        return SubStr(stamp, 1, 8)
    }

    digits := RegExReplace(s, "[^0-9]", "")

    if (StrLen(digits) >= 8)
        return SubStr(digits, 1, 8)

    return ""
}

SSOK_Expense_CardCompare_DateDisplay(dateKey)
{
    if (dateKey = "")
        return ""

    if (InStr(dateKey, "-") || InStr(dateKey, "."))
        dateKey := RegExReplace(dateKey, "[^0-9]", "")

    if (StrLen(dateKey) < 8)
        return dateKey

    return SubStr(dateKey,1,4) . "-" . SubStr(dateKey,5,2) . "-" . SubStr(dateKey,7,2)
}

SSOK_Expense_CardCompare_DateListDisplay(dateList)
{
    parts := StrSplit(dateList, " / ")
    out := ""

    for _, p in parts
    {
        if (out != "")
            out .= " / "

        out .= SSOK_Expense_CardCompare_DateDisplay(p)
    }

    return out
}

SSOK_Expense_CardCompare_FirstDateKey(dateList)
{
    if (dateList = "")
        return ""

    pos := InStr(dateList, " / ")

    if (pos)
        return SubStr(dateList, 1, pos - 1)

    return dateList
}

SSOK_Expense_CardCompare_DateDiff(a, b)
{
    if (a = "" || b = "")
        return 999999

    x := a . "000000"
    y := b . "000000"

    EnvSub, x, %y%, Days

    if (x < 0)
        x := 0 - x

    return x
}

SSOK_Expense_CardCompare_Amount(value)
{
    s := Trim(value . "")

    if (s = "")
        return ""

    s := StrReplace(s, ",", "")
    s := StrReplace(s, "원", "")
    s := RegExReplace(s, "[^0-9\.-]", "")

    if !RegExMatch(s, "^-?\d+(?:\.\d+)?$")
        return ""

    return Round(s + 0)
}

SSOK_Expense_CardCompare_CellText(cell)
{
    try value := cell.Value2
    catch
        value := ""

    return Trim(value . "", " `t`r`n")
}

SSOK_Expense_CardCompare_HeaderKey(s)
{
    s := s . ""
    s := StrReplace(s, "`r", "")
    s := StrReplace(s, "`n", "")
    s := RegExReplace(s, "\s+", "")
    ; 엑셀 내보내기의 열 제목 끝 정렬 표시(위/아래 삼각형)를 제외합니다.
    s := RegExReplace(s, "[" . Chr(0x25B2) . Chr(0x25BC) . Chr(0x25B3) . Chr(0x25BD) . "]+$", "")
    return s
}

SSOK_Expense_CardCompare_NormalizeMerchant(s)
{
    s := s . ""
    s := StrReplace(s, "(주)", "")
    s := StrReplace(s, "㈜", "")
    s := StrReplace(s, "주식회사", "")
    s := RegExReplace(s, "[\s\(\)\[\]\{\}\._\-]+", "")
    StringLower, s, s
    return s
}

SSOK_Expense_CardCompare_ArrayPushUnique(ByRef arr, value)
{
    if (value = "")
        return

    for _, old in arr
    {
        if (old = value)
            return
    }

    arr.Push(value)
}

SSOK_Expense_CardCompare_Join(arr, sep := ", ")
{
    out := ""

    for _, value in arr
    {
        if (out != "")
            out .= sep

        out .= value
    }

    return out
}

SSOK_Expense_CardCompare_FormatMoney(value)
{
    value := Round(value)
    s := value . ""
    sign := ""

    if (SubStr(s,1,1) = "-")
    {
        sign := "-"
        s := SubStr(s,2)
    }

    out := ""

    while (StrLen(s) > 3)
    {
        out := "," . SubStr(s, -2) . out
        s := SubStr(s, 1, StrLen(s) - 3)
    }

    return sign . s . out
}




; ============================================================================
; 업무추진비공개
; A = 공개용 서식 Excel
; B = 거래처별 실적 Excel
;
; 작성 범위
; - B의 가장 최근 사용월 = 해당월
; - 해당월 집행내역 작성
; - 사용시간 / 집행대상 = 공란
; - 회의비 / 경조사 / 위문 / 격려 / 물품 구입 등 자동 분류
; - 유형별 사용현황의 전월까지 사용실적 / 당월 사용실적 / 합계 작성
; - 예산액은 수정하지 않음
; ============================================================================

SSOK_Expense_WorkPublic_PastePrev:
    path := SSOK_Expense_GetCopiedFilePath()
    if (path = "")
    {
        MsgBox, 48, 업무추진비공개, 탐색기에서 공개 서식 Excel을 Ctrl+C로 복사한 뒤 다시 눌러 주세요.
        return
    }
    SSOK_WorkPublicPrevPath := path
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicPrevDrop, %path%
    Gosub, SSOK_Expense_WorkPublic_UpdateStatus
return

SSOK_Expense_WorkPublic_PasteCurrent:
    path := SSOK_Expense_GetCopiedFilePath()
    if (path = "")
    {
        MsgBox, 48, 업무추진비공개, 탐색기에서 B 원본자료 Excel을 Ctrl+C로 복사한 뒤 다시 눌러 주세요.
        return
    }
    SSOK_WorkPublicCurrentPath := path
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCurrentDrop, %path%
    Gosub, SSOK_Expense_WorkPublic_UpdateStatus
return


SSOK_Expense_WorkPublic_PasteCard:
    path := SSOK_Expense_GetCopiedFilePath()
    if (path = "")
    {
        MsgBox, 48, 업무추진비공개, 탐색기에서 카드승인내역 Excel을 Ctrl+C로 복사한 뒤 다시 눌러 주세요.
        return
    }
    SSOK_WorkPublicCardPath := path
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCardDrop, %path%
    Gosub, SSOK_Expense_WorkPublic_UpdateStatus
return

SSOK_Expense_WorkPublic_BrowsePrev:
    FileSelectFile, picked, 3,, 공개 서식 Excel 선택, Excel 파일 (*.xlsx; *.xls)
    if (ErrorLevel)
        return
    SSOK_WorkPublicPrevPath := picked
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicPrevDrop, %picked%
    Gosub, SSOK_Expense_WorkPublic_UpdateStatus
return

SSOK_Expense_WorkPublic_BrowseCurrent:
    FileSelectFile, picked, 3,, B 원본자료 Excel 선택, Excel 파일 (*.xlsx; *.xls)
    if (ErrorLevel)
        return
    SSOK_WorkPublicCurrentPath := picked
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCurrentDrop, %picked%
    Gosub, SSOK_Expense_WorkPublic_UpdateStatus
return

SSOK_Expense_WorkPublic_BrowseCard:
    FileSelectFile, picked, 3,, C 카드 승인내역 Excel 선택, Excel 파일 (*.xlsx; *.xls)
    if (ErrorLevel)
        return
    SSOK_WorkPublicCardPath := picked
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCardDrop, %picked%
    Gosub, SSOK_Expense_WorkPublic_UpdateStatus
return

SSOK_Expense_WorkPublic_UpdateStatus:
    Gui, SSOKWorkPublic:Submit, NoHide

    hasA := FileExist(SSOK_WorkPublicPrevPath)
    hasB := FileExist(SSOK_WorkPublicCurrentPath)
    hasC := FileExist(SSOK_WorkPublicCardPath)

    status := ""
    if (hasA)
        status .= "A "
    if (hasB)
        status .= "B "
    if (hasC)
        status .= "C "
    if (status != "")
        status := RTrim(status) . " 자료 입력 완료"

    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, %status%
return

SSOK_Expense_WorkPublic_Check:
    ; 초기화: 선택한 파일 경로만 비웁니다.
    SSOK_WorkPublicPrevPath := ""
    SSOK_WorkPublicCurrentPath := ""
    SSOK_WorkPublicCardPath := ""
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicPrevDrop, 전월 업무추진비 집행내역 Excel 파일을 여기에 놓아주세요 (선택)
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCurrentDrop, 원인행위 집행실적 Excel 파일을 여기에 놓아주세요 (필수)
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCardDrop, 카드승인내역 Excel 파일을 여기에 놓아주세요 (선택)
    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus,
return

SSOK_Expense_WorkPublic_Convert:
    Gui, SSOKWorkPublic:Submit, NoHide

    ; A 공개 서식은 선택사항입니다.
    ; A가 없으면 프로그램에 내장된 기본 업무추진비 서식을 자동으로 사용합니다.
    if (!FileExist(SSOK_WorkPublicCurrentPath))
    {
        MsgBox, 48, 업무추진비공개, B 원본자료 Excel을 확인해 주세요.
        return
    }

    outputPath := SSOK_Expense_WorkPublic_BuildOutputPath(SSOK_WorkPublicPrevPath, SSOK_WorkPublicCurrentPath)

    GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 작업중입니다. 잠시만 기다려 주세요.

    if (SSOK_WorkPublicCardPath != "" && !FileExist(SSOK_WorkPublicCardPath))
    {
        MsgBox, 48, 업무추진비공개, C 카드 승인내역 Excel을 확인해 주세요.
        return
    }

    if !SSOK_Expense_WorkPublic_ConvertCore(SSOK_WorkPublicPrevPath, SSOK_WorkPublicCurrentPath, SSOK_WorkPublicCardPath, outputPath, resultReport, errMsg)
    {
        GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 실패
        MsgBox, 48, 업무추진비공개, %errMsg%
        return
    }

    openCount := 0

    if IsObject(SSOK_WorkPublicGeneratedPaths)
    {
        for _, generatedPath in SSOK_WorkPublicGeneratedPaths
        {
            if FileExist(generatedPath)
            {
                Run, %generatedPath%,, UseErrorLevel
                if (!ErrorLevel)
                    openCount++
            }
        }
    }

    if (FileExist(SSOK_WorkPublicCardPath))
    {
        if (openCount > 1)
            GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 완료 - %openCount%개 월별 Excel / C 승인시간 %SSOK_WorkPublicCardTimeMatched%건 반영
        else if (openCount = 1)
            GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 완료 - C 승인시간 %SSOK_WorkPublicCardTimeMatched%건 반영
        else
            GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 완료 - C 승인시간 %SSOK_WorkPublicCardTimeMatched%건 반영
    }
    else
    {
        if (openCount > 1)
            GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 완료 - %openCount%개 월별 Excel을 열었습니다.
        else if (openCount = 1)
            GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 완료 - 결과 Excel을 열었습니다.
        else
            GuiControl, SSOKWorkPublic:, SSOK_WorkPublicStatus, 작성 완료 - 결과파일을 저장했습니다.
    }
return

SSOKWorkPublicGuiDropFiles:
    SSOK_Expense_WorkPublic_HandleDrop(A_GuiEvent, A_GuiControl)
return

SSOKWorkPublicGuiClose:
SSOKWorkPublicGuiEscape:
    Gui, SSOKWorkPublic:Destroy
return

SSOK_Expense_WorkPublic_Show()
{
    global SSOK_WorkPublicPrevPath, SSOK_WorkPublicCurrentPath, SSOK_WorkPublicCardPath
    global SSOK_WorkPublicStatus
    global SSOK_WorkPublicPrevDrop, SSOK_WorkPublicCurrentDrop, SSOK_WorkPublicCardDrop

    Gui, SSOKWorkPublic:Destroy
    Gui, SSOKWorkPublic:New, +ToolWindow, 업무용도구 - 업무추진비공개
    Gui, SSOKWorkPublic:Margin, 20, 18
    Gui, SSOKWorkPublic:Color, F7FBFF

    Gui, SSOKWorkPublic:Font, s13 Bold, Malgun Gothic
    Gui, SSOKWorkPublic:Add, Text, x20 y16 w820 h30 c005BAC, 업무용도구 - 업무추진비공개

    Gui, SSOKWorkPublic:Font, s10 Bold, Malgun Gothic
    prevDisplay := FileExist(SSOK_WorkPublicPrevPath) ? SSOK_WorkPublicPrevPath : "전월 업무추진비 집행내역 Excel 파일을 여기에 놓아주세요 (선택)"
    Gui, SSOKWorkPublic:Add, Text, x20 y58 w820 h76 +Border Center 0x200 vSSOK_WorkPublicPrevDrop c555555, %prevDisplay%

    currentDisplay := FileExist(SSOK_WorkPublicCurrentPath) ? SSOK_WorkPublicCurrentPath : "원인행위 집행실적 Excel 파일을 여기에 놓아주세요 (필수)"
    Gui, SSOKWorkPublic:Add, Text, x20 y150 w820 h76 +Border Center 0x200 vSSOK_WorkPublicCurrentDrop c555555, %currentDisplay%

    Gui, SSOKWorkPublic:Font, s9 Norm, Malgun Gothic
    Gui, SSOKWorkPublic:Add, Text, x20 y238 w820 h24 c555555, 자료출처 1: 학교회계-지출관리-지출장부-지출실적조회-원인행위-예산거래처별실적조회
    Gui, SSOKWorkPublic:Add, Text, x20 y264 w820 h24 c555555, * 세출세목명: 일반업무추진비로 조회
    Gui, SSOKWorkPublic:Add, Text, x20 y290 w820 h24 c555555, 자료출처 2: 학교회계-지출관리-지출처리-원인행위목록-업무추진비목록
    Gui, SSOKWorkPublic:Add, Text, x20 y316 w820 h24 c555555, * 상세내역 입력된 것만 보기 해제 후 조회

    Gui, SSOKWorkPublic:Font, s10 Bold, Malgun Gothic
    cardDisplay := FileExist(SSOK_WorkPublicCardPath) ? SSOK_WorkPublicCardPath : "카드승인내역 Excel 파일을 여기에 놓아주세요 (선택)"
    Gui, SSOKWorkPublic:Add, Text, x20 y352 w820 h76 +Border Center 0x200 vSSOK_WorkPublicCardDrop c555555, %cardDisplay%

    Gui, SSOKWorkPublic:Font, s9 Norm, Malgun Gothic
    Gui, SSOKWorkPublic:Add, Text, x20 y440 w820 h24 c555555, 자료출처: 학교회계-지출관리-기타관리-카드승인내역조회
    Gui, SSOKWorkPublic:Add, Text, x20 y470 w820 h1 Hidden vSSOK_WorkPublicStatus,

    Gui, SSOKWorkPublic:Add, Button, x20 y486 w150 h38 gSSOK_Expense_WorkPublic_Check, 초기화
    Gui, SSOKWorkPublic:Add, Button, x184 yp w150 h38 gSSOK_Expense_WorkPublic_Convert Default, 작업실행

    Gui, SSOKWorkPublic:Show, w860 h544 Center, 업무용도구 - 업무추진비공개
}


; ============================================================================
; Windows 탐색기에서 Ctrl+C로 복사한 파일 경로 가져오기 (CF_HDROP)
; ============================================================================

SSOK_Expense_DropExcelFiles(dropText)
{
    files := []

    ; GuiDropFiles의 A_GuiEvent는 줄바꿈으로 구분된 전체 경로
    normalized := StrReplace(dropText, "`r`n", "`n")
    normalized := StrReplace(normalized, "`r", "`n")

    for _, raw in StrSplit(normalized, "`n")
    {
        path := Trim(raw, " `t" . Chr(34))
        if (path = "")
            continue

        if !RegExMatch(path, "i)\.(xlsx|xls)$")
            continue

        if FileExist(path)
            files.Push(path)
    }

    return files
}

SSOK_Expense_CardCompare_HandleDrop(dropText, targetControl := "")
{
    global SSOK_CardCompareUsePath, SSOK_CardCompareStatementPath

    files := SSOK_Expense_DropExcelFiles(dropText)
    if (!IsObject(files) || !files.Length())
    {
        MsgBox, 48, 법인카드내역비교, Excel 파일(.xlsx 또는 .xls)만 끌어 놓을 수 있습니다.
        return
    }

    ; 정확한 입력칸 위에 놓으면 해당 칸에 우선 등록
    if (targetControl = "SSOK_CardCompareUsePath")
    {
        SSOK_CardCompareUsePath := files[1]
        GuiControl, SSOKCardCompare:, SSOK_CardCompareUsePath, % SSOK_CardCompareUsePath

        if (files.Length() >= 2)
        {
            SSOK_CardCompareStatementPath := files[2]
            GuiControl, SSOKCardCompare:, SSOK_CardCompareStatementPath, % SSOK_CardCompareStatementPath
        }
    }
    else if (targetControl = "SSOK_CardCompareStatementPath")
    {
        SSOK_CardCompareStatementPath := files[1]
        GuiControl, SSOKCardCompare:, SSOK_CardCompareStatementPath, % SSOK_CardCompareStatementPath

        if (files.Length() >= 2)
        {
            SSOK_CardCompareUsePath := files[2]
            GuiControl, SSOKCardCompare:, SSOK_CardCompareUsePath, % SSOK_CardCompareUsePath
        }
    }
    else
    {
        ; GUI 빈 곳에 놓거나 두 파일을 한 번에 놓으면 빈 칸부터 순서대로 채움
        for _, path in files
        {
            if (SSOK_CardCompareUsePath = "")
            {
                SSOK_CardCompareUsePath := path
                GuiControl, SSOKCardCompare:, SSOK_CardCompareUsePath, %path%
            }
            else if (SSOK_CardCompareStatementPath = "")
            {
                SSOK_CardCompareStatementPath := path
                GuiControl, SSOKCardCompare:, SSOK_CardCompareStatementPath, %path%
            }
            else
            {
                ; 두 칸이 모두 찼을 때 한 파일을 다시 드롭하면 첫 번째 칸 교체
                SSOK_CardCompareUsePath := path
                GuiControl, SSOKCardCompare:, SSOK_CardCompareUsePath, %path%
            }
        }
    }

    Gosub, SSOK_Expense_CardCompare_UpdateStatus
}


; ============================================================================
; 업무추진비공개 - 실제 변환
; ============================================================================

SSOK_Expense_WorkPublic_Preflight(templatePath, sourcePath, ByRef report, ByRef errMsg)
{
    report := ""
    errMsg := ""

    templatePath := Trim(templatePath)
    sourcePath := Trim(sourcePath)

    if (templatePath = "" || !FileExist(templatePath))
    {
        errMsg := "A 공개 서식 Excel을 확인해 주세요."
        return false
    }

    if (sourcePath = "" || !FileExist(sourcePath))
    {
        errMsg := "B 원본자료 Excel을 확인해 주세요."
        return false
    }

    if !RegExMatch(templatePath, "i)\.(xlsx|xls)$")
    {
        errMsg := "A 공개 서식은 Excel 파일(.xlsx 또는 .xls)이어야 합니다."
        return false
    }

    if !RegExMatch(sourcePath, "i)\.(xlsx|xls)$")
    {
        errMsg := "B 원본자료은 Excel 파일(.xlsx 또는 .xls)이어야 합니다."
        return false
    }

    if (SSOK_Expense_WorkPublic_NormalizePath(templatePath) = SSOK_Expense_WorkPublic_NormalizePath(sourcePath))
    {
        errMsg := "A와 B에 같은 파일을 선택했습니다.`n서로 다른 Excel 파일을 선택해 주세요."
        return false
    }

    aInfo := SSOK_Expense_WorkPublic_GetWorkbookInfo(templatePath, aErr)
    if !IsObject(aInfo)
    {
        errMsg := "A 공개 서식 확인 실패:`n" . aErr
        return false
    }

    bInfo := SSOK_Expense_WorkPublic_GetWorkbookInfo(sourcePath, bErr)
    if !IsObject(bInfo)
    {
        errMsg := "B 원본자료 확인 실패:`n" . bErr
        return false
    }

    outputPath := SSOK_Expense_WorkPublic_BuildOutputPath(templatePath, sourcePath)

    report := "사전점검이 완료되었습니다."
    report .= "`n`n[A] 공개 서식"
    report .= "`n- 파일: " . aInfo.fileName
    report .= "`n- 시트: " . aInfo.sheetCount . "개"
    report .= "`n- 구조: " . aInfo.sheetSummary

    report .= "`n`n[B] 거래처별 실적"
    report .= "`n- 파일: " . bInfo.fileName
    report .= "`n- 시트: " . bInfo.sheetCount . "개"
    report .= "`n- 구조: " . bInfo.sheetSummary

    report .= "`n`n[작성 규칙]"
    report .= "`n- 거래처별 실적의 가장 최근 월을 해당월로 사용"
    report .= "`n- 사용시간 / 집행대상은 공란"
    report .= "`n- 예산액은 수정하지 않음"
    report .= "`n- 전월까지 사용실적은 서식의 기존 누계를 사용"

    report .= "`n`n[예정 결과파일]"
    report .= "`n" . outputPath
    report .= "`n`n원본 A/B 파일은 수정하지 않습니다."

    return true
}

SSOK_Expense_WorkPublic_GetWorkbookInfo(path, ByRef errMsg)
{
    errMsg := ""
    xl := ""
    wb := ""

    try
    {
        xl := ComObjCreate("Excel.Application")
        xl.Visible := false
        xl.DisplayAlerts := false
        xl.EnableEvents := false
        xl.AskToUpdateLinks := false
        try xl.AutomationSecurity := 3

        wb := xl.Workbooks.Open(path, 0, true)

        SplitPath, path, fileName

        sheetCount := wb.Worksheets.Count
        sheetSummary := ""

        Loop, %sheetCount%
        {
            ws := wb.Worksheets(A_Index)
            used := ws.UsedRange

            rowCount := used.Rows.Count
            colCount := used.Columns.Count

            if (sheetSummary != "")
                sheetSummary .= " / "

            sheetSummary .= ws.Name . " " . rowCount . "행×" . colCount . "열"
        }

        if (sheetSummary = "")
            sheetSummary := "사용 시트 없음"

        return {fileName:fileName
            , sheetCount:sheetCount
            , sheetSummary:sheetSummary}
    }
    catch e
    {
        errMsg := e.Message
        return ""
    }
    finally
    {
        try
        {
            if IsObject(wb)
                wb.Close(false)
        }

        try
        {
            if IsObject(xl)
                xl.Quit()
        }

        wb := ""
        xl := ""
    }
}

SSOK_Expense_WorkPublic_BuildOutputPath(templatePath, sourcePath, currentMonth := "")
{
    SplitPath, sourcePath, sourceName, sourceDir,, sourceBase

    if (sourceDir = "")
        sourceDir := A_ScriptDir

    ext := "xlsx"

    if (FileExist(templatePath))
    {
        SplitPath, templatePath,,, templateExt
        if (templateExt != "")
            ext := templateExt
    }

    if (currentMonth != "" && StrLen(currentMonth) >= 6)
    {
        monthNum := SubStr(currentMonth, 5, 2) + 0
        return sourceDir . "\업무추진비 집행내역(" . monthNum . "월)." . ext
    }

    ; 실제 사용월을 읽기 전의 임시 경로
    return sourceDir . "\" . sourceBase . "_업무추진비공개." . ext
}

SSOK_Expense_WorkPublic_NormalizePath(path)
{
    path := Trim(path)
    path := StrReplace(path, "/", "\")
    StringLower, path, path
    return path
}

SSOK_Expense_WorkPublic_ReadReferenceValues(xlRef, templatePath, ByRef budgetAmount, ByRef priorAmount, ByRef errMsg)
{
    budgetAmount := ""
    priorAmount := ""
    errMsg := ""

    if !FileExist(templatePath)
        return true

    wbRef := ""

    try
    {
        wbRef := xlRef.Workbooks.Open(templatePath, 0, true)

        layout := SSOK_Expense_WorkPublic_FindActualTemplateLayout(wbRef, layoutErr)
        if !IsObject(layout)
        {
            errMsg := "A 공개서식에서 예산액/전월까지 위치를 찾지 못했습니다.`n`n" . layoutErr
            return false
        }

        wsRef := layout.ws

        budgetAmount := SSOK_Expense_WorkPublic_Amount(wsRef.Cells(layout.budgetRow, layout.budgetCol).Value2)

        ; A 공개서식에서 가져올 전월까지 실적 = 기존 누계값
        priorAmount := SSOK_Expense_WorkPublic_Amount(wsRef.Cells(layout.budgetRow, layout.cumCol).Value2)

        return true
    }
    catch e
    {
        errMsg := "A 공개서식 참고값을 읽는 중 오류가 발생했습니다.`n`n" . e.Message
        return false
    }
    finally
    {
        try
        {
            if IsObject(wbRef)
                wbRef.Close(false)
        }

        wbRef := ""
    }
}

SSOK_Expense_WorkPublic_GetMonthList(rows)
{
    months := []
    seen := {}
    monthText := ""

    for _, row in rows
    {
        ym := SubStr(row.date, 1, 6)

        if (StrLen(ym) != 6)
            continue

        if !seen.HasKey(ym)
        {
            seen[ym] := true
            monthText .= ym . "`n"
        }
    }

    monthText := RTrim(monthText, "`n")

    if (monthText = "")
        return months

    ; YYYYMM 숫자 오름차순: 202608 -> 202609 -> ...
    Sort, monthText, N

    for _, ym in StrSplit(monthText, "`n")
    {
        ym := Trim(ym)
        if (ym != "")
            months.Push(ym)
    }

    return months
}

SSOK_Expense_WorkPublic_ConvertCore(templatePath, sourcePath, cardPath, ByRef outputPath, ByRef resultReport, ByRef errMsg)
{
    global SSOK_WorkPublicGeneratedPaths, SSOK_WorkPublicCardTimeMatched

    SSOK_WorkPublicGeneratedPaths := []
    SSOK_WorkPublicCardTimeMatched := 0
    resultReport := ""
    errMsg := ""

    xl := ""
    wbSource := ""
    wbCard := ""
    wbOut := ""
    stage := "준비"
    outputPath := ""

    try
    {
        stage := "Excel 실행"
        xl := ComObjCreate("Excel.Application")
        xl.Visible := false
        xl.DisplayAlerts := false
        xl.EnableEvents := false
        xl.AskToUpdateLinks := false
        try xl.AutomationSecurity := 3

        stage := "B 원본자료 열기"
        wbSource := xl.Workbooks.Open(sourcePath, 0, true)

        stage := "B 원본자료 형식 판별 및 읽기"
        if !SSOK_Expense_WorkPublic_ReadActualSource(wbSource, sourceRows, sourceInfo, sourceErr)
        {
            errMsg := "B 원본자료를 읽지 못했습니다.`n`n" . sourceErr
            return false
        }

        ; ---------------------------------------------------------
        ; C 카드 승인내역이 있으면 승인시간을 읽어 B 자료의 시간보다 우선 적용
        ; 매칭 기준: 금액 + 사용처, 중복 후보는 같은 날짜 우선
        ; ---------------------------------------------------------
        if FileExist(cardPath)
        {
            stage := "C 카드 승인내역 열기"
            wbCard := xl.Workbooks.Open(cardPath, 0, true)

            stage := "C 카드 승인내역 읽기"
            if !SSOK_Expense_WorkPublic_ReadCardApprovals(wbCard, cardApprovals, cardErr)
            {
                errMsg := cardErr
                return false
            }

            stage := "C 승인시간 매칭"
            SSOK_WorkPublicCardTimeMatched := SSOK_Expense_WorkPublic_ApplyCardApprovalTimes(sourceRows, cardApprovals)

            wbCard.Close(false)
            wbCard := ""
        }

        ; B 원본 내용은 sourceRows에 모두 읽었으므로 여기서 닫아 Excel 부담을 줄임
        if IsObject(wbSource)
        {
            wbSource.Close(false)
            wbSource := ""
        }

        ; ---------------------------------------------------------
        ; A 공개서식은 출력용 서식으로 사용하지 않습니다.
        ; A에서 가져오는 값은 예산액 / 전월까지 사용실적 두 가지뿐입니다.
        ; ---------------------------------------------------------
        hasReferenceA := FileExist(templatePath)
        refBudget := ""
        refPrior := ""

        if (hasReferenceA)
        {
            stage := "A 공개서식 참고값 읽기"
            if !SSOK_Expense_WorkPublic_ReadReferenceValues(xl, templatePath, refBudget, refPrior, refErr)
            {
                errMsg := refErr
                return false
            }
        }

        ; ---------------------------------------------------------
        ; 원본에 있는 모든 월을 추출해서 오래된 월부터 순서대로 작성
        ; 예: 202608, 202609 -> 8월 파일 + 9월 파일 모두 생성
        ; ---------------------------------------------------------
        months := SSOK_Expense_WorkPublic_GetMonthList(sourceRows)

        if (!IsObject(months) || !months.Length())
        {
            errMsg := "B 원본자료에서 작성할 업무추진비 사용월을 찾지 못했습니다."
            return false
        }

        ; 첫 달은 사용자가 넣은 A 서식이 있으면 그것을 사용.
        ; A가 없으면 내장 기본서식을 사용.
        ; 두 번째 달부터는 바로 앞에서 생성한 월별 파일을 다음 달의 서식으로 이어서 사용합니다.
        ; 결과 Excel의 서식은 항상 내장 기본서식을 사용합니다.
        ; A는 예산액/전월까지 값만 참고합니다.
        runningCum := 0
        firstMonth := true
        generatedPaths := []

        for _, currentMonth in months
        {
            stage := currentMonth . "월 자료 준비"

            currentRows := []
            summary := {}
            summary["회의비"] := 0
            summary["위문격려"] := 0
            summary["경조사비"] := 0
            summary["물품기타"] := 0

            for _, row in sourceRows
            {
                if (SubStr(row.date, 1, 6) != currentMonth)
                    continue

                currentRows.Push(row)

                if summary.HasKey(row.category)
                    summary[row.category] += row.amount
                else
                    summary["물품기타"] += row.amount
            }

            if (!currentRows.Length())
                continue

            SSOK_Expense_WorkPublic_SortActualRows(currentRows)

            monthOutputPath := SSOK_Expense_WorkPublic_BuildOutputPath(templatePath, sourcePath, currentMonth)

            ; -----------------------------------------------------
            ; 해당 월 결과파일 만들기
            ; A 공개서식 유무와 관계없이 항상 내장 기본서식을 사용합니다.
            ; -----------------------------------------------------
            stage := currentMonth . "월 결과파일 만들기"

            if FileExist(monthOutputPath)
            {
                FileDelete, %monthOutputPath%
                if FileExist(monthOutputPath)
                {
                    errMsg := "기존 결과파일을 지우지 못했습니다.`n파일이 열려 있는지 확인해 주세요.`n`n" . monthOutputPath
                    return false
                }
            }

            stage := currentMonth . "월 내장 기본서식 만들기"
            if !SSOK_Expense_WorkPublic_CreateBuiltInTemplate(monthOutputPath, templateErr)
            {
                errMsg := "내장 기본서식을 만들지 못했습니다.`n`n" . templateErr
                return false
            }

            ; -----------------------------------------------------
            ; 해당 월 서식 작성
            ; -----------------------------------------------------
            stage := currentMonth . "월 업무추진비 서식 열기"
            wbOut := xl.Workbooks.Open(monthOutputPath, 0, false)

            stage := currentMonth . "월 실제 서식 구조 확인"
            layout := SSOK_Expense_WorkPublic_FindActualTemplateLayout(wbOut, layoutErr)

            if !IsObject(layout)
            {
                errMsg := "업무추진비 서식의 작성 위치를 찾지 못했습니다.`n`n" . layoutErr
                return false
            }

            ws := layout.ws

            ; A에서 가져오는 값은 예산액 / 전월까지 사용실적뿐입니다.
            ; A가 없으면 모든 월의 전월까지는 공란 처리합니다.
            if (!hasReferenceA)
                prevCum := 0
            else if (firstMonth)
                prevCum := (refPrior = "") ? 0 : refPrior
            else
                prevCum := runningCum

            currentTotal := 0
            for _, row in currentRows
                currentTotal += row.amount

            ; 카테고리별 서식 빈칸 수 확인
            if !SSOK_Expense_WorkPublic_CheckActualCapacity(layout, currentRows, capacityErr)
            {
                errMsg := currentMonth . "월: " . capacityErr
                return false
            }

            stage := currentMonth . "월 기존 사용내역 지우기"
            SSOK_Expense_WorkPublic_ClearActualDetail(ws, layout)

            stage := currentMonth . "월 사용내역 작성"
            SSOK_Expense_WorkPublic_WriteActualDetail(ws, layout, currentRows)

            stage := currentMonth . "월 유형별 사용현황 작성"
            SSOK_Expense_WorkPublic_WriteActualTypeSummary(ws, layout, summary, currentTotal)

            stage := currentMonth . "월 집행총괄 작성"

            ; A가 있으면 예산액은 A 값만 가져와 현재 내장서식에 적용합니다.
            if (hasReferenceA && refBudget != "")
                ws.Cells(layout.budgetRow, layout.budgetCol).Value2 := refBudget

            ; A가 없으면 예산액/전월까지 공란.
            ; A가 있으면 첫 달은 A의 전월까지, 이후 달은 앞 달 누계를 전월까지로 사용.
            noReferenceA := !hasReferenceA
            SSOK_Expense_WorkPublic_WriteActualOverall(ws, layout, currentMonth, prevCum, currentTotal, noReferenceA)

            ; A 미입력 시 저장 직전에도 예산액/전월실적을 최종 강제 공란
            if (!hasReferenceA)
            {
                try ws.Cells(layout.budgetRow, layout.budgetCol).ClearContents()
                try ws.Cells(layout.budgetRow, layout.priorCol).ClearContents()
                try ws.Cells(layout.budgetRow, layout.budgetCol).Value2 := ""
                try ws.Cells(layout.budgetRow, layout.priorCol).Value2 := ""
            }

            ; 작업 중 자동계산을 꺼 두었으므로 저장 직전에 해당 시트만 한 번 계산
            try ws.Calculate()

            stage := currentMonth . "월 결과 저장"
            wbOut.Save()
            wbOut.Close(false)
            wbOut := ""

            runningCum := prevCum + currentTotal
            generatedPaths.Push(monthOutputPath)
            SSOK_WorkPublicGeneratedPaths.Push(monthOutputPath)

            ; 다음 달도 내장 기본서식을 새로 사용하고,
            ; 값은 runningCum으로만 이어갑니다.
            outputPath := monthOutputPath
            firstMonth := false
        }

        if (!generatedPaths.Length())
        {
            errMsg := "B 원본자료에서 작성할 업무추진비 집행내역을 찾지 못했습니다."
            return false
        }

        ; 월별 결과파일이 실제로 모두 생성되었는지 최종 확인
        for _, generatedPath in generatedPaths
        {
            if !FileExist(generatedPath)
            {
                errMsg := "월별 업무추진비 결과파일 생성 확인에 실패했습니다.`n`n" . generatedPath
                return false
            }
        }

        ; 완료 팝업은 띄우지 않지만 내부 상태용으로 생성 결과를 남김
        resultReport := generatedPaths.Length() . "개월 업무추진비 집행내역 작성 완료"
        for _, path in generatedPaths
            resultReport .= "`n" . path

        return true
    }
    catch e
    {
        errMsg := "업무추진비 공개자료 작성 중 오류가 발생했습니다."
        errMsg .= "`n`n오류 단계: " . stage
        errMsg .= "`n`n" . e.Message
        return false
    }
    finally
    {
        try
        {
            if IsObject(wbOut)
                wbOut.Close(false)
        }

        try
        {
            if IsObject(wbSource)
                wbSource.Close(false)
        }

        try
        {
            if IsObject(wbCard)
                wbCard.Close(false)
        }

        try
        {
            if IsObject(xl)
                xl.Quit()
        }

        wbOut := ""
        wbSource := ""
        wbCard := ""
        xl := ""
    }
}


; ============================================================================
; 업무추진비공개 - 실제 업로드 파일 구조 전용
; A: "1 업무추진비 집행내역.xlsx" (이전 달 공개 서식)
; B: "예산거래처별실적(원인행위)" (해당월 집행자료)
; ============================================================================

SSOK_Expense_WorkPublic_ReadCardApprovals(wb, ByRef approvals, ByRef errMsg)
{
    approvals := []
    errMsg := ""

    Loop, % wb.Worksheets.Count
    {
        ws := wb.Worksheets(A_Index)

        if !SSOK_Expense_WorkPublic_FindCardApprovalColumns(ws, headerRow, cols)
            continue

        ; 속도개선: 금액/사용처 열은 이미 헤더 탐색에서 확인됨
        ; 실제 데이터가 있는 마지막 행을 직접 계산
        lastRow := ws.Cells(ws.Rows.Count, cols.amount).End(-4162).Row
        lastRow2 := ws.Cells(ws.Rows.Count, cols.merchant).End(-4162).Row

        if (lastRow2 > lastRow)
            lastRow := lastRow2

        r := headerRow + 1

        while (r <= lastRow)
        {
            amount := SSOK_Expense_WorkPublic_Amount(ws.Cells(r, cols.amount).Value2)
            merchant := SSOK_Expense_WorkPublic_CellText(ws.Cells(r, cols.merchant))

            if (amount != "" && merchant != "")
            {
                dateKey := ""
                timeText := ""

                if (cols.datetime)
                {
                    dtValue := ws.Cells(r, cols.datetime).Value2
                    dateKey := SSOK_Expense_WorkPublic_DateKey(dtValue)
                    timeText := SSOK_Expense_WorkPublic_ApprovalTimeDisplay(dtValue)
                }
                else
                {
                    if (cols.date)
                        dateKey := SSOK_Expense_WorkPublic_DateKey(ws.Cells(r, cols.date).Value2)

                    if (cols.time)
                        timeText := SSOK_Expense_WorkPublic_ApprovalTimeDisplay(ws.Cells(r, cols.time).Value2)
                }

                if (timeText != "")
                {
                    approvals.Push({date:dateKey
                        , time:timeText
                        , amount:amount
                        , merchant:merchant
                        , businessNo:(cols.businessNo ? SSOK_Expense_WorkPublic_CellText(ws.Cells(r, cols.businessNo)) : "")
                        , used:false})
                }
            }

            r++
        }

        if (approvals.Length())
            return true
    }

    errMsg := "C 카드 승인내역에서 승인일시(또는 승인시간), 금액, 사용처/가맹점 열을 찾지 못했습니다."
    errMsg .= "`n`n인식 예: 승인일시 / 승인금액 / 가맹점명"
    return false
}

SSOK_Expense_WorkPublic_FindCardApprovalColumns(ws, ByRef headerRow, ByRef cols)
{
    used := ws.UsedRange
    firstRow := used.Row
    firstCol := used.Column
    totalRows := used.Rows.Count
    totalCols := used.Columns.Count

    ; 1차: 일반적인 카드 승인내역은 상단/좌측에 있으므로 빠르게 탐색
    fastRows := totalRows
    fastCols := totalCols

    if (fastRows > 25)
        fastRows := 25
    if (fastCols > 60)
        fastCols := 60

    Loop, %fastRows%
    {
        r := firstRow + A_Index - 1
        temp := {datetime:0, date:0, time:0, amount:0, merchant:0, businessNo:0}

        Loop, %fastCols%
        {
            c := firstCol + A_Index - 1
            key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            if (InStr(key,"사업자번호") || InStr(key,"사업자등록번호"))
                temp.businessNo := c

            if (!temp.datetime && (InStr(key,"승인일시") || InStr(key,"이용일시") || InStr(key,"거래일시") || InStr(key,"사용일시")))
                temp.datetime := c
            else if (!temp.date && (InStr(key,"승인일자") || InStr(key,"이용일자") || InStr(key,"거래일자") || InStr(key,"사용일자") || InStr(key,"결제일자")))
                temp.date := c
            else if (!temp.time && (InStr(key,"승인시간") || InStr(key,"이용시간") || InStr(key,"거래시간") || InStr(key,"사용시간")))
                temp.time := c

            if (!temp.amount && (InStr(key,"승인금액") || InStr(key,"이용금액") || InStr(key,"사용금액") || InStr(key,"결제금액") || InStr(key,"매출금액") || key = "금액"))
                temp.amount := c

            if (!temp.merchant && (InStr(key,"가맹점명") || InStr(key,"가맹점") || InStr(key,"사용처") || InStr(key,"거래처") || InStr(key,"업체명")))
                temp.merchant := c
        }

        if (temp.amount && temp.merchant && (temp.datetime || temp.time))
        {
            headerRow := r
            cols := temp
            return true
        }
    }

    ; 2차 fallback: 특수한 파일은 기존처럼 최대 100행/100열까지 확인
    maxRows := totalRows
    maxCols := totalCols

    if (maxRows > 100)
        maxRows := 100
    if (maxCols > 100)
        maxCols := 100

    if (maxRows = fastRows && maxCols = fastCols)
        return false

    Loop, %maxRows%
    {
        r := firstRow + A_Index - 1

        ; 1차에서 이미 본 범위는 건너뜀
        if (A_Index <= fastRows)
            startColIndex := fastCols + 1
        else
            startColIndex := 1

        temp := {datetime:0, date:0, time:0, amount:0, merchant:0, businessNo:0}

        cIndex := startColIndex
        while (cIndex <= maxCols)
        {
            c := firstCol + cIndex - 1
            key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            if (InStr(key,"사업자번호") || InStr(key,"사업자등록번호"))
                temp.businessNo := c

            if (!temp.datetime && (InStr(key,"승인일시") || InStr(key,"이용일시") || InStr(key,"거래일시") || InStr(key,"사용일시")))
                temp.datetime := c
            else if (!temp.date && (InStr(key,"승인일자") || InStr(key,"이용일자") || InStr(key,"거래일자") || InStr(key,"사용일자") || InStr(key,"결제일자")))
                temp.date := c
            else if (!temp.time && (InStr(key,"승인시간") || InStr(key,"이용시간") || InStr(key,"거래시간") || InStr(key,"사용시간")))
                temp.time := c

            if (!temp.amount && (InStr(key,"승인금액") || InStr(key,"이용금액") || InStr(key,"사용금액") || InStr(key,"결제금액") || InStr(key,"매출금액") || key = "금액"))
                temp.amount := c

            if (!temp.merchant && (InStr(key,"가맹점명") || InStr(key,"가맹점") || InStr(key,"사용처") || InStr(key,"거래처") || InStr(key,"업체명")))
                temp.merchant := c

            cIndex++
        }

        ; 1차 범위 바깥에 머리글이 섞여 있는 특수형식은 전체행을 다시 확인
        if (A_Index <= fastRows && (temp.amount || temp.merchant || temp.datetime || temp.time))
        {
            cIndex := 1
            while (cIndex <= fastCols)
            {
                c := firstCol + cIndex - 1
                key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            if (InStr(key,"사업자번호") || InStr(key,"사업자등록번호"))
                temp.businessNo := c

                if (!temp.datetime && (InStr(key,"승인일시") || InStr(key,"이용일시") || InStr(key,"거래일시") || InStr(key,"사용일시")))
                    temp.datetime := c
                else if (!temp.date && (InStr(key,"승인일자") || InStr(key,"이용일자") || InStr(key,"거래일자") || InStr(key,"사용일자") || InStr(key,"결제일자")))
                    temp.date := c
                else if (!temp.time && (InStr(key,"승인시간") || InStr(key,"이용시간") || InStr(key,"거래시간") || InStr(key,"사용시간")))
                    temp.time := c

                if (!temp.amount && (InStr(key,"승인금액") || InStr(key,"이용금액") || InStr(key,"사용금액") || InStr(key,"결제금액") || InStr(key,"매출금액") || key = "금액"))
                    temp.amount := c

                if (!temp.merchant && (InStr(key,"가맹점명") || InStr(key,"가맹점") || InStr(key,"사용처") || InStr(key,"거래처") || InStr(key,"업체명")))
                    temp.merchant := c

                cIndex++
            }
        }

        if (temp.amount && temp.merchant && (temp.datetime || temp.time))
        {
            headerRow := r
            cols := temp
            return true
        }
    }

    return false
}

SSOK_Expense_WorkPublic_ApprovalTimeDisplay(value)
{
    s := Trim(value . "", " `t`r`n")
    if (s = "")
        return ""

    ; Excel 일시/시간 serial 값
    if RegExMatch(s, "^-?[0-9]+(?:\.[0-9]+)?$")
    {
        n := s + 0
        frac := n - Floor(n)

        if (n >= 0 && n < 1)
            frac := n

        if (frac >= 0)
        {
            totalMinutes := Floor((frac * 1440) + 0.00001)
            if (totalMinutes >= 1440)
                totalMinutes := Mod(totalMinutes, 1440)

            hh := Floor(totalMinutes / 60)
            mm := Mod(totalMinutes, 60)
            return Format("{:02}:{:02}", hh, mm)
        }
    }

    ; 텍스트 예: 2026-09-21 12:32:48 -> 12:32
    if RegExMatch(s, "(\d{1,2})\s*:\s*(\d{1,2})", m)
    {
        hh := m1 + 0
        mm := m2 + 0

        if (hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59)
            return Format("{:02}:{:02}", hh, mm)
    }

    ; 텍스트 예: 12시 32분
    if RegExMatch(s, "(\d{1,2})\s*시\s*(\d{1,2})\s*분", m)
    {
        hh := m1 + 0
        mm := m2 + 0

        if (hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59)
            return Format("{:02}:{:02}", hh, mm)
    }

    return ""
}

SSOK_Expense_WorkPublic_MerchantMatchKey(value)
{
    s := SSOK_Expense_WorkPublic_HeaderKey(value)
    s := StrReplace(s, "주식회사", "")
    s := StrReplace(s, "유한회사", "")
    s := StrReplace(s, "(주)", "")
    s := RegExReplace(s, "[\(\)\[\]\{\}\-_.,/\\]", "")
    return s
}

SSOK_Expense_WorkPublic_MerchantMatches(a, b)
{
    ak := SSOK_Expense_WorkPublic_MerchantMatchKey(a)
    bk := SSOK_Expense_WorkPublic_MerchantMatchKey(b)

    if (ak = "" || bk = "")
        return false

    if (ak = bk)
        return true

    if (StrLen(ak) >= 3 && StrLen(bk) >= 3)
    {
        if (InStr(ak, bk) || InStr(bk, ak))
            return true
    }

    return false
}

SSOK_Expense_WorkPublic_FindAmountCombination(sourceRows, candidateIndexes, targetAmount)
{
    result := []

    if (!IsObject(candidateIndexes) || candidateIndexes.Length() < 2)
        return result

    n := candidateIndexes.Length()

    ; 실제 예산분할은 보통 2~4행이므로 최대 4개 조합까지 탐색
    ; 2개 조합
    Loop, % n
    {
        i := A_Index
        if (i >= n)
            break

        Loop, % n - i
        {
            j := i + A_Index
            idx1 := candidateIndexes[i]
            idx2 := candidateIndexes[j]

            if (sourceRows[idx1].amount + sourceRows[idx2].amount = targetAmount)
                return [idx1, idx2]
        }
    }

    ; 3개 조합
    if (n >= 3)
    {
        Loop, % n
        {
            i := A_Index
            if (i > n - 2)
                break

            j := i + 1
            while (j <= n - 1)
            {
                k := j + 1
                while (k <= n)
                {
                    idx1 := candidateIndexes[i]
                    idx2 := candidateIndexes[j]
                    idx3 := candidateIndexes[k]

                    sum := sourceRows[idx1].amount + sourceRows[idx2].amount + sourceRows[idx3].amount
                    if (sum = targetAmount)
                        return [idx1, idx2, idx3]

                    k++
                }
                j++
            }
        }
    }

    ; 4개 조합
    if (n >= 4)
    {
        Loop, % n
        {
            i := A_Index
            if (i > n - 3)
                break

            j := i + 1
            while (j <= n - 2)
            {
                k := j + 1
                while (k <= n - 1)
                {
                    l := k + 1
                    while (l <= n)
                    {
                        idx1 := candidateIndexes[i]
                        idx2 := candidateIndexes[j]
                        idx3 := candidateIndexes[k]
                        idx4 := candidateIndexes[l]

                        sum := sourceRows[idx1].amount + sourceRows[idx2].amount + sourceRows[idx3].amount + sourceRows[idx4].amount
                        if (sum = targetAmount)
                            return [idx1, idx2, idx3, idx4]

                        l++
                    }
                    k++
                }
                j++
            }
        }
    }

    return result
}

SSOK_Expense_WorkPublic_ApprovalMerchantMatches(row, approval)
{
    ; 표기 차이가 있어도 사업자번호가 같으면 같은 업체로 확인합니다.
    rowId := RegExReplace(row.businessNo . "", "[^0-9]", "")
    approvalId := RegExReplace(approval.businessNo . "", "[^0-9]", "")
    if (StrLen(rowId) = 10 && StrLen(approvalId) = 10 && rowId = approvalId)
        return true
    return SSOK_Expense_WorkPublic_MerchantMatches(row.merchant, approval.merchant)
}

SSOK_Expense_WorkPublic_ApplyCardApprovalTimes(ByRef sourceRows, ByRef approvals)
{
    matched := 0

    if (!IsObject(sourceRows) || !IsObject(approvals))
        return matched

    ; ------------------------------------------------------------
    ; 1단계: 기존 방식 - B 한 행의 금액과 C 승인금액이 정확히 같은 1:1 매칭
    ; ------------------------------------------------------------
    for rowIndex, row in sourceRows
    {
        bestIndex := 0
        bestScore := -1
        rowMerchantKey := SSOK_Expense_WorkPublic_MerchantMatchKey(row.merchant)

        for approvalIndex, approval in approvals
        {
            if (approval.used)
                continue

            if (approval.amount != row.amount)
                continue

            if !SSOK_Expense_WorkPublic_ApprovalMerchantMatches(row, approval)
                continue

            score := 100
            approvalMerchantKey := SSOK_Expense_WorkPublic_MerchantMatchKey(approval.merchant)

            if (rowMerchantKey = approvalMerchantKey)
                score += 20

            ; 같은 날짜를 최우선
            if (row.date != "" && approval.date != "" && row.date = approval.date)
                score += 50

            if (score > bestScore)
            {
                bestScore := score
                bestIndex := approvalIndex
            }
        }

        if (bestIndex)
        {
            sourceRows[rowIndex].time := approvals[bestIndex].time
            sourceRows[rowIndex].cardMatched := true
            approvals[bestIndex].used := true
            matched++
        }
    }

    ; ------------------------------------------------------------
    ; 2단계: 예산 분할 매칭
    ; 실제 카드는 1번 결제했지만 B에서 예산 때문에 2개 이상으로 나뉜 경우
    ; 같은 날짜 + 같은 사용처의 미매칭 B 행 합계가 C 승인금액과 같으면
    ; 공개자료에서는 실제 카드 승인 1건으로 합칩니다.
    ; ------------------------------------------------------------
    for approvalIndex, approval in approvals
    {
        if (approval.used)
            continue

        candidateIndexes := []

        for rowIndex, row in sourceRows
        {
            if (row.HasKey("cardMatched") && row.cardMatched)
                continue

            if (row.HasKey("mergedAway") && row.mergedAway)
                continue

            if (approval.date != "" && row.date != "" && row.date != approval.date)
                continue

            if !SSOK_Expense_WorkPublic_ApprovalMerchantMatches(row, approval)
                continue

            candidateIndexes.Push(rowIndex)
        }

        if (candidateIndexes.Length() < 2)
            continue

        groupIndexes := SSOK_Expense_WorkPublic_FindAmountCombination(sourceRows, candidateIndexes, approval.amount)

        if (!IsObject(groupIndexes) || groupIndexes.Length() < 2)
            continue

        ; 첫 행을 대표행으로 사용하고 나머지는 제거표시
        firstIndex := groupIndexes[1]
        mergedRow := sourceRows[firstIndex]

        mergedTitle := ""
        mergedTarget := ""
        mergedPlace := ""
        mergedCategory := mergedRow.category

        for _, idx in groupIndexes
        {
            r := sourceRows[idx]

            if (mergedTitle = "" && r.title != "")
                mergedTitle := r.title

            if (mergedTarget = "" && r.target != "")
                mergedTarget := r.target

            if (mergedPlace = "" && r.place != "")
                mergedPlace := r.place
        }

        sourceRows[firstIndex].amount := approval.amount
        sourceRows[firstIndex].time := approval.time
        sourceRows[firstIndex].cardMatched := true
        sourceRows[firstIndex].cardMerged := true

        if (mergedTitle != "")
            sourceRows[firstIndex].title := mergedTitle
        if (mergedTarget != "")
            sourceRows[firstIndex].target := mergedTarget
        if (mergedPlace != "")
            sourceRows[firstIndex].place := mergedPlace

        ; 대표행 외 나머지 분할행 제거
        Loop, % groupIndexes.Length()
        {
            if (A_Index = 1)
                continue
            idx := groupIndexes[A_Index]
            sourceRows[idx].mergedAway := true
        }

        approvals[approvalIndex].used := true
        matched++
    }

    ; mergedAway 행 실제 제거
    cleaned := []
    for _, row in sourceRows
    {
        if (row.HasKey("mergedAway") && row.mergedAway)
            continue
        cleaned.Push(row)
    }

    sourceRows := cleaned
    return matched
}

SSOK_Expense_WorkPublic_ReadActualSource(wb, ByRef rows, ByRef info, ByRef errMsg)
{
    rows := []
    info := ""
    errMsg := ""

    try
        ws := wb.Worksheets(1)
    catch e
    {
        errMsg := "B 원본자료의 첫 번째 시트를 열지 못했습니다.`n`n" . e.Message
        return false
    }

    ; 형식 1: 예산거래처별실적(원인행위)
    vendorH1 := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(3,1)))
    vendorH4 := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(3,4)))
    vendorH6 := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(3,6)))
    isVendorFormat := (vendorH1 = "일자" && vendorH4 = "제목" && InStr(vendorH6, "원인행위"))

    ; 형식 2: 업무추진비목록
    workH3 := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(1,3)))
    workH4 := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(1,4)))
    workH5 := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(1,5)))
    workH7 := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(1,7)))
    isWorkListFormat := (InStr(workH3, "원인행위일자") && workH4 = "제목" && InStr(workH5, "원인행위금액") && InStr(workH7, "사용처"))

    if (isVendorFormat)
        return SSOK_Expense_WorkPublic_ReadVendorSource(ws, rows, info, errMsg)

    if (isWorkListFormat)
        return SSOK_Expense_WorkPublic_ReadWorkListSource(ws, rows, info, errMsg)

    errMsg := "지원하지 않는 B 원본자료 형식입니다."
    errMsg .= "`n`n지원 형식:"
    errMsg .= "`n1) 예산거래처별실적(원인행위)"
    errMsg .= "`n2) 업무추진비목록"
    return false
}

SSOK_Expense_WorkPublic_FindActualSourceColumns(ws, ByRef headerRow, ByRef cols)
{
    used := ws.UsedRange
    firstRow := used.Row
    firstCol := used.Column
    maxRows := used.Rows.Count
    maxCols := used.Columns.Count

    if (maxRows > 80)
        maxRows := 80
    if (maxCols > 80)
        maxCols := 80

    Loop, %maxRows%
    {
        r := firstRow + A_Index - 1
        temp := {date:0, title:0, amount:0, type:0, detail1:0, detail2:0
            , costItem:0, budgetItem:0, merchant:0, payment:0}

        Loop, %maxCols%
        {
            c := firstCol + A_Index - 1
            key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            if (key = "일자")
                temp.date := c
            else if (key = "제목")
                temp.title := c
            else if (key = "원인행위액" || key = "원인행위금액")
                temp.amount := c
            else if (key = "유형")
                temp.type := c
            else if (key = "세부항목")
                temp.detail1 := c
            else if (key = "산출내역")
                temp.detail2 := c
            else if (key = "원가통계비목")
                temp.costItem := c
            else if (key = "목")
                temp.budgetItem := c
            else if (key = "수령인")
                temp.merchant := c
            else if (key = "지급방법")
                temp.payment := c
        }

        if (temp.date && temp.title && temp.amount)
        {
            headerRow := r
            cols := temp
            return true
        }
    }

    return false
}

SSOK_Expense_WorkPublic_ReadVendorSource(ws, ByRef rows, ByRef info, ByRef errMsg)
{
    rows := []
    info := ""
    errMsg := ""

    ; 속도개선: 실제 일자(A열)가 있는 마지막 행까지만 처리
    lastRow := ws.Cells(ws.Rows.Count, 1).End(-4162).Row  ; xlUp

    currentMonth := ""

    r := 4
    while (r <= lastRow)
    {
        dateKey := SSOK_Expense_WorkPublic_DateKey(ws.Cells(r,1).Value2)

        if (dateKey != "")
        {
            amount := SSOK_Expense_WorkPublic_Amount(ws.Cells(r,6).Value2)

            if (amount != "" && amount != 0)
            {
                budgetItem := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,11))

                if InStr(SSOK_Expense_WorkPublic_HeaderKey(budgetItem), "업무추진비")
                {
                    title := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,4))
                    titleKey := SSOK_Expense_WorkPublic_HeaderKey(title)

                    ; 학교장 직책급 업무수행경비는 무조건 제외
                    if !(InStr(titleKey, "학교장") && InStr(titleKey, "직책급업무수행경비"))
                    {
                        merchant := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,14))

                        extra := ""
                        for _, c in [7,9,10,13]
                        {
                            t := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c))
                            if (t != "")
                                extra .= " " . t
                        }

                        category := SSOK_Expense_WorkPublic_ClassifyActual(title, extra)

                        rows.Push({date:dateKey
                            , title:title
                            , amount:amount
                            , merchant:merchant
                            , businessNo:SSOK_Expense_WorkPublic_CellText(ws.Cells(r,18))
                            , place:""
                            , time:""
                            , target:""
                            , category:category
                            , sourceType:"vendor"})

                        ym := SubStr(dateKey, 1, 6)
                        if (currentMonth = "" || ym > currentMonth)
                            currentMonth := ym
                    }
                }
            }
        }

        r++
    }

    if (!rows.Length())
    {
        errMsg := "예산거래처별실적에서 공개할 업무추진비 집행내역을 찾지 못했습니다."
        return false
    }

    info := {sheetName:ws.Name
        , headerRow:3
        , currentMonth:currentMonth
        , sourceType:"vendor"}

    return true
}

SSOK_Expense_WorkPublic_ReadWorkListSource(ws, ByRef rows, ByRef info, ByRef errMsg)
{
    rows := []
    info := ""
    errMsg := ""

    ; 속도개선: 원인행위일자(C열)의 실제 마지막 데이터 행까지만 처리
    lastRow := ws.Cells(ws.Rows.Count, 3).End(-4162).Row  ; xlUp

    currentMonth := ""

    r := 2
    while (r <= lastRow)
    {
        rowNo := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,2))

        ; 합계 행 제외
        if (SSOK_Expense_WorkPublic_HeaderKey(rowNo) = "합계")
        {
            r++
            continue
        }

        dateKey := SSOK_Expense_WorkPublic_DateKey(ws.Cells(r,3).Value2)

        if (dateKey != "")
        {
            amount := SSOK_Expense_WorkPublic_Amount(ws.Cells(r,5).Value2)

            if (amount != "" && amount != 0)
            {
                title := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,4))
                titleKey := SSOK_Expense_WorkPublic_HeaderKey(title)

                ; 학교장 직책급 업무수행경비는 무조건 제외
                if !(InStr(titleKey, "학교장") && InStr(titleKey, "직책급업무수행경비"))
                {
                    merchant := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,7))
                    attendees := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,8))
                    attendeeCount := SSOK_Expense_WorkPublic_Amount(ws.Cells(r,9).Value2)
                    place := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,10))
                    timeText := SSOK_Expense_WorkPublic_TimeDisplay(ws.Cells(r,11).Value2)
                    targetText := SSOK_Expense_WorkPublic_TargetDisplay(attendees, attendeeCount)

                    category := SSOK_Expense_WorkPublic_ClassifyActual(title)

                    rows.Push({date:dateKey
                        , title:title
                        , amount:amount
                        , merchant:merchant
                        , place:place
                        , time:timeText
                        , target:targetText
                        , category:category
                        , sourceType:"worklist"})

                    ym := SubStr(dateKey, 1, 6)
                    if (currentMonth = "" || ym > currentMonth)
                        currentMonth := ym
                }
            }
        }

        r++
    }

    if (!rows.Length())
    {
        errMsg := "업무추진비목록에서 공개할 집행내역을 찾지 못했습니다."
        return false
    }

    info := {sheetName:ws.Name
        , headerRow:1
        , currentMonth:currentMonth
        , sourceType:"worklist"}

    return true
}

SSOK_Expense_WorkPublic_TimeDisplay(value)
{
    s := Trim(value . "", " `t`r`n")
    if (s = "")
        return ""

    ; Excel 시간 값이 숫자일 때 HH:mm으로 변환
    if RegExMatch(s, "^-?[0-9]+(?:\.[0-9]+)?$")
    {
        n := s + 0
        frac := n - Floor(n)

        if (n >= 0 && n < 1)
            frac := n

        if (frac > 0)
        {
            totalMinutes := Round(frac * 1440)
            if (totalMinutes >= 1440)
                totalMinutes -= 1440

            hh := Floor(totalMinutes / 60)
            mm := Mod(totalMinutes, 60)
            return Format("{:02}:{:02}", hh, mm)
        }
    }

    s := RegExReplace(s, "[`r`n]+", " ")
    s := RegExReplace(s, "[ `t]+", " ")
    return Trim(s)
}

SSOK_Expense_WorkPublic_TargetDisplay(attendees, attendeeCount)
{
    names := Trim(attendees . "", " `t`r`n,")
    names := RegExReplace(names, "[`r`n]+", ", ")
    names := RegExReplace(names, "[ `t]+", " ")

    count := attendeeCount + 0
    if (count > 0)
        count := Round(count)

    ; 예: 홍길동, 이순신 등 5명
    if (names != "" && count > 0)
        return names . " 등 " . count . "명"

    if (names != "")
        return names

    if (count > 0)
        return count . "명"

    return ""
}

SSOK_Expense_WorkPublic_MerchantPlaceDisplay(merchant, place)
{
    merchant := Trim(merchant . "", " `t`r`n")
    place := Trim(place . "", " `t`r`n")

    if (place = "")
        return merchant

    if (merchant = "")
        return place

    mKey := SSOK_Expense_WorkPublic_HeaderKey(merchant)
    pKey := SSOK_Expense_WorkPublic_HeaderKey(place)

    ; 같은 내용이면 중복하지 않음
    if (InStr(mKey, pKey) || InStr(pKey, mKey))
        return merchant

    ; 공개서식에 별도 장소 열이 없으므로 업체명 칸에 같이 표기
    return merchant . " (" . place . ")"
}

SSOK_Expense_WorkPublic_ClassifyActual(title, extra := "")
{
    ; 제목을 최우선으로 분류합니다.
    ; 예: "내방객용 물품 구입"의 산출내역에 '협의회'가 있어도 물품구입으로 분류.
    t := SSOK_Expense_WorkPublic_HeaderKey(title)
    e := SSOK_Expense_WorkPublic_HeaderKey(extra)
    all := t . e

    if (InStr(t,"경조") || InStr(t,"조의") || InStr(t,"부의")
        || InStr(t,"축의") || InStr(t,"근조") || InStr(t,"조문")
        || InStr(t,"장례") || InStr(t,"결혼"))
        return "경조사비"

    if (InStr(t,"위문") || InStr(t,"위로") || InStr(t,"병문")
        || InStr(t,"격려") || InStr(t,"포상") || InStr(t,"표창")
        || InStr(t,"사기진작") || InStr(t,"격려품"))
        return "위문격려"

    if (InStr(t,"물품구입") || InStr(t,"물품구매")
        || InStr(t,"구입") || InStr(t,"구매") || InStr(t,"소모품")
        || InStr(t,"기념품") || InStr(t,"선물") || InStr(t,"용품"))
        return "물품기타"

    if (InStr(t,"회의") || InStr(t,"간담") || InStr(t,"협의")
        || InStr(t,"토론") || InStr(t,"설명회") || InStr(t,"오찬")
        || InStr(t,"만찬") || InStr(t,"다과") || InStr(t,"식사"))
        return "회의비"

    ; 제목으로 판단되지 않을 때만 세부항목/산출내역 등을 보조로 사용
    if (InStr(all,"경조사비") || InStr(all,"경조"))
        return "경조사비"

    if (InStr(all,"위문") || InStr(all,"격려"))
        return "위문격려"

    if (InStr(all,"회의") || InStr(all,"간담") || InStr(all,"협의"))
        return "회의비"

    ; 직책급 업무수행경비 등은 공개서식의 '물품구입비, 기타운영비 등'으로 처리
    return "물품기타"
}

SSOK_Expense_WorkPublic_MapPayment(s)
{
    key := SSOK_Expense_WorkPublic_HeaderKey(s)

    if InStr(key, "카드")
        return "법인카드"

    if InStr(key, "계좌이체")
        return "계좌이체"

    return Trim(s)
}

SSOK_Expense_WorkPublic_FindActualTemplateLayout(wb, ByRef errMsg)
{
    errMsg := ""

    ; ------------------------------------------------------------
    ; 실제 업로드한 "1 업무추진비 집행내역.xlsx" 서식의 확정 좌표를 사용합니다.
    ; Excel COM으로 전체 셀을 순회하지 않으므로 0x800A03EC 오류를 피합니다.
    ;
    ; A1:I40
    ; 1. 집행총괄       : 2~6행
    ; 2. 유형별 사용현황: 8~11행
    ; 3. 사용 내역      : 13~40행
    ; ------------------------------------------------------------
    try
        ws := wb.Worksheets(1)
    catch e
    {
        errMsg := "업무추진비 서식의 첫 번째 시트를 열지 못했습니다.`n`n" . e.Message
        return ""
    }

    ; 최소한의 기준 셀만 확인합니다.
    ; 셀 전체 검색은 하지 않습니다.
    titleText := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(1,1)))
    summaryText := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(2,1)))
    typeText := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(8,1)))
    detailText := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(13,1)))

    if !InStr(titleText, "업무추진비집행내역")
    {
        errMsg := "A1에서 업무추진비 집행내역 제목을 확인하지 못했습니다."
        return ""
    }

    if !InStr(summaryText, "집행총괄")
    {
        errMsg := "A2에서 '1. 집행총괄'을 확인하지 못했습니다."
        return ""
    }

    if !InStr(typeText, "유형별사용현황")
    {
        errMsg := "A8에서 '2. 유형별 사용현황'을 확인하지 못했습니다."
        return ""
    }

    if !InStr(detailText, "업무추진비사용내역")
    {
        errMsg := "A13에서 '3. 업무추진비 사용 내역'을 확인하지 못했습니다."
        return ""
    }

    ; 실제 서식의 데이터 입력칸
    groups := {}

    ; 회의비: 기본 표시행 20~28행 + 숨김 예비행 29, 15~19행
    ; 9건을 초과하면 예비행을 자동으로 표시해서 사용합니다.
    meetingSlots := [20,21,22,23,24,25,26,27,28,29,15,16,17,18,19]

    groups["회의비"] := {groupRow:15
        , subtotalRow:30
        , slots:meetingSlots}

    ; 위문·격려: 31행, 32행 소계
    encourageSlots := [31]
    groups["위문격려"] := {groupRow:31
        , subtotalRow:32
        , slots:encourageSlots}

    ; 경조사비: 33행, 34행 소계
    condolenceSlots := [33]
    groups["경조사비"] := {groupRow:33
        , subtotalRow:34
        , slots:condolenceSlots}

    ; 물품구입비·기타운영비: 35~38행, 39행 소계
    otherSlots := [35,36,37,38]
    groups["물품기타"] := {groupRow:35
        , subtotalRow:39
        , slots:otherSlots}

    return {ws:ws
        ; 제목
        , titleRow:1
        , titleCol:1

        ; 1. 집행총괄
        , budgetRow:5
        , budgetCol:2
        , priorCol:4
        , currentCol:5
        , cumCol:6
        , budgetRatioRow:6

        ; 2. 유형별 사용현황
        , typeHeaderRow:9
        , typeAmountRow:10
        , typeRatioRow:11
        , typeCols:{meeting:2
            , encourage:4
            , condolence:5
            , other:6
            , total:8}

        ; 3. 업무추진비 사용 내역
        , detailHeaderRow:14
        , detailCols:{date:2
            , time:3
            , content:4
            , amount:6
            , target:7
            , merchant:8
            , payment:9}

        , groups:groups
        , totalRow:40}
}

SSOK_Expense_WorkPublic_FindActualSubtotalRow(ws, startRow, lastRow)
{
    r := startRow

    while (r <= lastRow)
    {
        ; 소계가 병합셀 어디에 있든 해당 행 전체를 확인
        Loop, 9
        {
            c := A_Index
            key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            if (key = "소계")
                return r
        }

        r++
    }

    return 0
}

SSOK_Expense_WorkPublic_VisibleRows(ws, startRow, endRow)
{
    rows := []

    r := startRow
    while (r <= endRow)
    {
        hidden := false
        try hidden := ws.Rows(r).Hidden

        if (!hidden)
            rows.Push(r)

        r++
    }

    return rows
}

SSOK_Expense_WorkPublic_CheckActualCapacity(layout, rows, ByRef errMsg)
{
    errMsg := ""
    counts := {"회의비":0, "위문격려":0, "경조사비":0, "물품기타":0}

    for _, row in rows
    {
        if counts.HasKey(row.category)
            counts[row.category]++
        else
            counts["물품기타"]++
    }

    for _, cat in ["회의비","위문격려","경조사비","물품기타"]
    {
        slots := layout.groups[cat].slots
        if (counts[cat] > slots.Length())
        {
            errMsg := "업무추진비 서식의 '" . SSOK_Expense_WorkPublic_ActualCategoryDisplay(cat) . "' 빈 행이 부족합니다."
            errMsg .= "`n필요: " . counts[cat] . "건 / 서식 빈 행: " . slots.Length() . "건"
            return false
        }
    }

    return true
}

SSOK_Expense_WorkPublic_ClearActualDetail(ws, layout)
{
    ; B:I 데이터 영역만 지워 A열 유형명/서식은 유지합니다.
    ; 셀을 하나씩 지우는 대신 4개 구간으로 일괄 처리하여 속도를 줄입니다.
    try ws.Range("B15:I29").ClearContents()

    ; 회의비 예비행은 기본적으로 숨겨 두고,
    ; 실제 건수가 9건을 넘을 때만 필요한 만큼 다시 표시합니다.
    try ws.Rows("15:19").Hidden := true
    try ws.Rows("29:29").Hidden := true
    try ws.Range("B31:I31").ClearContents()
    try ws.Range("B33:I33").ClearContents()
    try ws.Range("B35:I38").ClearContents()

    cols := layout.detailCols

    for _, cat in ["회의비","위문격려","경조사비","물품기타"]
    {
        g := layout.groups[cat]
        try ws.Cells(g.subtotalRow, cols.content).ClearContents()
        try ws.Cells(g.subtotalRow, cols.amount).ClearContents()
    }

    try ws.Cells(layout.totalRow, cols.content).ClearContents()
    try ws.Cells(layout.totalRow, cols.amount).ClearContents()
}

SSOK_Expense_WorkPublic_WriteActualDetail(ws, layout, rows)
{
    cols := layout.detailCols
    buckets := {"회의비":[], "위문격려":[], "경조사비":[], "물품기타":[]}

    for _, row in rows
    {
        cat := buckets.HasKey(row.category) ? row.category : "물품기타"
        buckets[cat].Push(row)
    }

    totalCount := 0
    totalAmount := 0

    for _, cat in ["회의비","위문격려","경조사비","물품기타"]
    {
        list := buckets[cat]
        slots := layout.groups[cat].slots
        subRow := layout.groups[cat].subtotalRow
        catTotal := 0

        usedCount := list.Length()

        ; 0건이어도 입력칸 1개는 항상 표시
        visibleCount := (usedCount > 0) ? usedCount : 1

        for slotIndex, slotRow in slots
        {
            if (slotIndex <= visibleCount)
                try ws.Rows(slotRow).Hidden := false
            else
                try ws.Rows(slotRow).Hidden := true
        }

        for idx, row in list
        {
            r := slots[idx]

            ; 사용일자
            try ws.Cells(r, cols.date).NumberFormat := "@"
            ws.Cells(r, cols.date).Value2 := SSOK_Expense_WorkPublic_DateDisplay(row.date)

            ; 예산거래처별실적은 공란 / 업무추진비목록은 K열 시간
            if (cols.time)
                ws.Cells(r, cols.time).Value2 := row.time

            ; 내역
            ws.Cells(r, cols.content).Value2 := row.title

            ; 금액
            ws.Cells(r, cols.amount).Value2 := row.amount

            ; 업무추진비목록: 참석자명단 + 참석자수 -> "홍길동, 이순신 등 5명"
            ; 예산거래처별실적: 공란
            if (cols.target)
                ws.Cells(r, cols.target).Value2 := row.target

            ; 예산거래처별실적: 수령인
            ; 업무추진비목록: 사용처(대표) + 장소
            merchantText := SSOK_Expense_WorkPublic_MerchantPlaceDisplay(row.merchant, row.place)
            ws.Cells(r, cols.merchant).Value2 := merchantText

            ; 경조사비만 계좌이체, 나머지는 모두 법인카드
            paymentText := (cat = "경조사비") ? "계좌이체" : "법인카드"
            ws.Cells(r, cols.payment).Value2 := paymentText

            catTotal += row.amount
        }

        ws.Cells(subRow, cols.content).Value2 := list.Length() . "건"
        ws.Cells(subRow, cols.amount).Value2 := catTotal

        totalCount += list.Length()
        totalAmount += catTotal
    }

    ws.Cells(layout.totalRow, cols.content).Value2 := totalCount
    ws.Cells(layout.totalRow, cols.amount).Value2 := totalAmount
}

SSOK_Expense_WorkPublic_WriteActualTypeSummary(ws, layout, summary, currentTotal)
{
    r := layout.typeAmountRow
    rr := layout.typeRatioRow
    c := layout.typeCols

    ws.Cells(r, c.meeting).Value2 := summary["회의비"]
    ws.Cells(r, c.encourage).Value2 := summary["위문격려"]
    ws.Cells(r, c.condolence).Value2 := summary["경조사비"]
    ws.Cells(r, c.other).Value2 := summary["물품기타"]
    ws.Cells(r, c.total).Value2 := currentTotal

    if (currentTotal > 0)
    {
        ws.Cells(rr, c.meeting).Value2 := summary["회의비"] / currentTotal
        ws.Cells(rr, c.encourage).Value2 := summary["위문격려"] / currentTotal
        ws.Cells(rr, c.condolence).Value2 := summary["경조사비"] / currentTotal
        ws.Cells(rr, c.other).Value2 := summary["물품기타"] / currentTotal
        ws.Cells(rr, c.total).Value2 := 1
    }
    else
    {
        ws.Cells(rr, c.meeting).Value2 := 0
        ws.Cells(rr, c.encourage).Value2 := 0
        ws.Cells(rr, c.condolence).Value2 := 0
        ws.Cells(rr, c.other).Value2 := 0
        ws.Cells(rr, c.total).Value2 := 0
    }
}

SSOK_Expense_WorkPublic_GetOrgName()
{
    global SSOK_IniFile, SSOK_ConfigDir

    iniFile := SSOK_IniFile
    if (iniFile = "" && SSOK_ConfigDir != "")
        iniFile := SSOK_ConfigDir . "\\ssok.ini"

    orgName := ""

    if (iniFile != "" && FileExist(iniFile))
    {
        IniRead, orgName, %iniFile%, MajorTodos, OrgName, __SSOK_EMPTY__
        if (orgName = "__SSOK_EMPTY__" || orgName = "ERROR")
            orgName := ""
    }

    orgName := Trim(orgName, " `t`r`n")

    ; 도담중 -> 도담중학교 / 도담초 -> 도담초등학교
    if (orgName != "")
    {
        if RegExMatch(orgName, "중$")
            orgName .= "학교"
        else if RegExMatch(orgName, "초$")
            orgName .= "등학교"
    }

    return orgName
}

SSOK_Expense_WorkPublic_CreateBuiltInTemplate(outputPath, ByRef errMsg)
{
    errMsg := ""

    b64 := ""
    b64 .= "UEsDBBQABgAIAAAAIQB0NlqmegEAAIQFAAATAAgCW0NvbnRlbnRfVHlwZXNdLnhtbCCiBAIooAACAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACsVM1OAjEQvpv4DpteDVvwYIxh4YB6VBLwAWo7sA3dtukMCG/vbEFiDEIIXLbZtvP9TGemP1w3rlhBQht8"
    b64 .= "JXplVxTgdTDWzyvxMX3tPIoCSXmjXPBQiQ2gGA5ub/rTTQQsONpjJWqi+CQl6hoahWWI4PlkFlKjiH/TXEalF2oO8r7bfZA6eAJPHWoxxKD/DDO1dFS8rHl7"
    b64 .= "q+TTelGMtvdaqkqoGJ3VilioXHnzh6QTZjOrwQS9bBi6xJhAGawBqHFlTJYZ0wSI2BgKeZAzgcPzSHeuSo7MwrC2Ee/Y+j8M7cn/rnZx7/wcyRooxirRm2rY"
    b64 .= "u1w7+RXS4jOERXkc5NzU5BSVjbL+R/cR/nwZZV56VxbS+svAJ3QQ1xjI/L1cQoY5QYi0cYDXTnsGPcVcqwRmQly986sL+I19QodWTo9qLpErJ2GPe4yfW3qc"
    b64 .= "QkSeGgnOF/DTom10JzIQJLKwb9JDxb5n5JFzsWNoZ5oBc4Bb5hk6+AYAAP//AwBQSwMEFAAGAAgAAAAhALVVMCP0AAAATAIAAAsACAJfcmVscy8ucmVscyCi"
    b64 .= "BAIooAACAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACskk1PwzAMhu9I/IfI99XdkBBCS3dB"
    b64 .= "SLshVH6ASdwPtY2jJBvdvyccEFQagwNHf71+/Mrb3TyN6sgh9uI0rIsSFDsjtnethpf6cXUHKiZylkZxrOHEEXbV9dX2mUdKeSh2vY8qq7iooUvJ3yNG0/FE"
    b64 .= "sRDPLlcaCROlHIYWPZmBWsZNWd5i+K4B1UJT7a2GsLc3oOqTz5t/15am6Q0/iDlM7NKZFchzYmfZrnzIbCH1+RpVU2g5abBinnI6InlfZGzA80SbvxP9fC1O"
    b64 .= "nMhSIjQS+DLPR8cloPV/WrQ08cudecQ3CcOryPDJgosfqN4BAAD//wMAUEsDBBQABgAIAAAAIQCRhdoPrwMAAJEIAAAPAAAAeGwvd29ya2Jvb2sueG1spFbd"
    b64 .= "bts2FL4f0HfQhNzKFGVbtoXYRWxHmIGkCJosuTQYibY4S6RGUbG8onfdE2zDbtrr3exqKIb2meKH6KFkOXFcDF4q2KT49/E753yH1PHLIomNOyozJnjfxA3b"
    b64 .= "NCgPRMj4vG/+eOVbXdPIFOEhiQWnfXNFM/Pl4MV3x0shF7dCLAwA4FnfjJRKPYSyIKIJyRoipRxGZkImREFTzlGWSkrCLKJUJTFybNtFCWHcrBA8eQiGmM1Y"
    b64 .= "QMciyBPKVQUiaUwU0M8ilmY1WhIcApcQuchTKxBJChC3LGZqVYKaRhJ4kzkXktzGYHaB20Yh4efCH9tQOPVOMLS3VcICKTIxUw2ARhXpPfuxjTDecUGx74PD"
    b64 .= "kFpI0jumY7hlJd1nsnK3WO4DGLa/GQ2DtEqteOC8Z6K1t9wcc3A8YzG9rqRrkDR9RRIdqdg0YpKp05ApGvbNDjTFku50yDwd5iyG0abddFwTDbZyvpBGSGck"
    b64 .= "j9UVCLmGh8xw3Z7T1jNBGCexopITRUeCK9Dhxq5v1VyJPYoEKNx4TX/OmaSQWKAvsBVKEnjkNrsgKjJyGVcezHTK/URt7DhWsmpkEZE0FYxXwkvBOYKTGLFk"
    b64 .= "lfN5JKY0V4rmyRTWhDnNpguJ6mTK0C+I5EpEQi1WCI4AWjTR/T9/rD98Wn/+eP/be/RI8WQ/vf6H5kmgHYnAk5W11ftTr4LR0qt1faGkAe+T8RnE9pLcQaRB"
    b64 .= "T+HmIJhAKHFzygPp4embrt/tOC4eW51TPLJarju2eif+yLJxT3e7w54/egvGSNcLBJgcbUSkoftmCxSzN3ROinoE217Owgcab+zNY+n6SVGPvdUG6+PymtFl"
    b64 .= "9iA33TSKG8ZDseybTtftglWrum1hB5rLcvSGhSqCKT27te37gbJ5BJRxu6MnQl5pan1zh9K4ouTDY+lihxJ6xKk8mYFbWRu8zKb1n7/e//1x/e/v67/e3X9+"
    b64 .= "B3eBPr5Ld5uG9PRmchLiMpz1esgfxmmo0xHQHrU2mNMi5knjQoJKpydwJegEDUh8WSPb5uDJtt8fnRxh72hy1LKP0SNA0M3uZgATQAbrquTYw7bT0+Rooc4y"
    b64 .= "VdaQPAxcNGx3h3az51gtH/tWC/dsazh0W1Z77DfbHTwenbZ9LRJ9u3mFRpw989DqonI1JSqHhNa5XLY9Xfqb3m3nrOrYuGonp7zXY23KZvV/TbyE2zumB072"
    b64 .= "rw+cOHp1fnV+4Nyz06vpjV/K4qvWIggIRK8OC6q/JgZfAAAA//8DAFBLAwQUAAYACAAAACEAkgeU7AQBAAA/AwAAGgAIAXhsL19yZWxzL3dvcmtib29rLnht"
    b64 .= "bC5yZWxzIKIEASigAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "rJLLasQwDEX3hf6D0b5xMn1QhnFm0VKYbZt+gHCUOExiB1t95O9rUjrJwJBusjFIwvceibvbf3et+CQfGmcVZEkKgqx2ZWNrBe/Fy80jiMBoS2ydJQUDBdjn"
    b64 .= "11e7V2qR46dgmj6IqGKDAsPcb6UM2lCHIXE92TipnO+QY+lr2aM+Yk1yk6YP0s81ID/TFIdSgT+UtyCKoY/O/2u7qmo0PTv90ZHlCxYy8NDGBUSBviZW8Fsn"
    b64 .= "kRHkZfvNmvYcz0KT+1jK8c2WGLI1Gb6cPwZDxBPHqRXkOFmEuV8TRmOrnww2doI5tZYucrdqKAx6Kt/Yx8zPszFv/8HIs9jnPwAAAP//AwBQSwMEFAAGAAgA"
    b64 .= "AAAhAL2dbVH+DgAAQ0EAABgAAAB4bC93b3Jrc2hlZXRzL3NoZWV0MS54bWy0XFlvI7kRfg+Q/yDoKcFiJPWp7oathSW1DiCbLDK7ybNGbtnCWGql1fYci/z3"
    b64 .= "FMkiWTykkW3FGFvjYrFIfizWwcM3P3/dPXVequa4rfe33aA36Haq/bq+3+4fbru//zb7kHU7x3a1v1891fvqtvutOnZ/Hv35Tzdf6ubz8bGq2g5I2B9vu49t"
    b64 .= "eyj6/eP6sdqtjr36UO2hZFM3u1ULvzYP/eOhqVb3vNLuqR8OBml/t9ruu0JC0Vwio95stutqWq+fd9W+FUKa6mnVQv+Pj9vDUUrbrS8Rt1s1n58PH9b17gAi"
    b64 .= "Pm2ftu03LrTb2a2L5cO+blafnmDcX4N4te58beBfCN+RbIbTnZZ223VTH+tN2wPJfdFnd/h5P++v1kqSO/6LxARxv6letmwCtajwbV0KEiUr1MKiNwpLlTAG"
    b64 .= "V1M8b+9vu38M8OsDfAbsx0D/kGX/7Y5uuJ782oxuDquH6mPV/n74telstu1v9a9AAF3t9kc3fcV1vwWFYCB0mmpz270LimWcMhbO8a9t9eVI/t9pV58+Vk/V"
    b64 .= "uq2gT0G309aHv1WbdlI9PUFlGPz3ut59XK/Y3A9hUahf/84UGngYka2BT3X9mUlfgpwB6zaXyvqxWrfbl0pInAUAwfE/vGvw/2IJv6vus+pyKLSjM752YNT3"
    b64 .= "1Wb1/NT+s/6yqLYPjy30OO0lgClTyuL+27Q6rmE1QAd6XOy6foLBws/ObstWNSjz6iv//LK9bx9vu+Gwl4YgYP18bOvdvwWRA6oqAQS8EvQbKwVZ7wd1YqwD"
    b64 .= "n7JOfrYR6AJvBD6xQjLoZcPzPUuxEnzKVn48nCFWgk/ZUtyLftAS2D7ePfiUwCW9H9SBAfM68CnrRCdw64t54go6XbWr0U1Tf+mAGYAJOx5WzKgGBchhEx7D"
    b64 .= "fIjZUipwYv5h4pmMOyYE6sFcQPUjaObLKA1u+i+gaWvkGSse0EVea+JQpg6ldCgzhzJ3KAuHsqSUPgxdjR/GetH428ft+vO4ZuvBD0YCwxZoMJG33QgWrUIj"
    b64 .= "iEw0poInZwuTVyptwkIQYtBPLSU2pSwVD1vfdFTMArx7VpmQ224Caqx7kFizijygOZonNXkmgicdqMFOkQIfutbQrFUiT6xqzRzKHCmJ4ln4+pNZqGEtbrEN"
    b64 .= "1EB/r60LTCRgmKkejgUlFRaQrZ4JUkKNj6AwC6jxyS18PDzhwOSZCZ4hqImSE1rrco48wpiz/iycHi6RMuR+hOoZ9PByxH6rDydXj1o8TCJwUdUIQ0vpBA94"
    b64 .= "xdHNZhQMozRlnj0aQpg3AAg2zP4EURozsqWLWFWjPxWUMOTCZsmHElScS8iCOA9zS0BpssequTAIs8zGH1uLuUXMozQMhhbLHFmICqtK0jYsBSXnS8FQWHBL"
    b64 .= "11ZYJvK2C15Ia4xlu8aCJc04YuOkP5aIWao1QUZt5aaCEke86pRUHfSSfBjkYZJF+WAIUxlYq7YUVSPRakmqZr0sy4JhGCUZKEA4SKLyg6UxM1E5ZzZ6M5oZ"
    b64 .= "7aZZOhjGEXxneTSMA8vCzbEqtxbcVC/U+NUEIY+7PsB2vt8OMyGwJLQlHDuUiUOZIkUrVulQ5k6thUNZUoqhfCxbu8THvMJzMpGW5wwtnzcWPMFAwzFxSVOX"
    b64 .= "VCJJAzJDipY0dygLQTnvhhWP7YbBLV4bIiYSgmrDddpOWfDkxiK2eCbIQ9YmSqZBXGi58tLHYznuma91azHPndYXghIMaNQUWj5vKZlEPkYdUQD1ruyJuEjL"
    b64 .= "FUWW+R5LpgH6D8Yg/E+Qug5hoti1u50iLRTubBaB7eISEuHNaBBd2rywODiv7XiQL5EyAUgf31zyaX+4kCQxIBjgT9DqT7Pg7MCWspZINY2ZuTTDeIWdCEQ4"
    b64 .= "f9ZLIU/CnO9mBOPow9Dk5FhRgeTVtmGKpDAQrsqoHvfCPE/TfJglUTqIs9hxOKVZHRAkrTuTJUaDPQWkT/PO3Z4u6EAh7rGCXVnqRrvBpamPN/VXqZ/IQWD+"
    b64 .= "pTccc8GwcEiI65KmkqTD3tIlzdyKc5e0cElLg2T4Lb49Yjkulqw5Ke9rFFLkFEbOF1lTIfZlIE2mYb0dDvLOcR4J58IlsR0dnnBzfTUH58th4h5o2LuGh8mG"
    b64 .= "kQra+T3yGIvSXmeCJ4LuqPDSzowhzuFjg5hK8VgxQCl5eMDFg7IZkkLavB3KIY/RvOXhFj4ey8MtZVs069UezpwPX4YUsQ21x+39fSV2zPxTc1G6FGBuQN1m"
    b64 .= "ZMcDyBTppTaRJOqHUBRdkEjSXDNZkQRNkkRyGEnSUfNSktwgOfClMdfECMNzaqIwm6CIIIkigsmQHkXJ+wr5EdU8rEgRQRJFBEkUESR5EPHlDT9E5LydFnF8"
    b64 .= "TkEQJEMtkERBEKSMgoAkCgJWpCAgiYKAJAoCkjwg+BKMd4IgInUDBMw5qCYgiYIgSAYISKIgYEUKApIoCEiiICDJA4Ivhbjm2sBInKqFIBlqgSSKiCAZiCCJ"
    b64 .= "IoIVKSJIooggiSKCJBcRiJPdSJ8j8g4zyoXedqliIAlgYNtJcRqyvR4ajE8kB9vNeBnBDkZofllmeIr8ABnxfnaGJZkIiLIdsY0Ux7DLYfZkLjloZBHbnk0y"
    b64 .= "GY7Vdm2SiXr6WA/E3Dr3Rfb+mThrmiDGZh7fAF+QCPj2pjJWihT4bB8w0F8W/xT5TfDtPWfJRMHHngjwYdvB2VOcy65Q9FMHfZRjoG/vTEtJF6HvC9/fgj6e"
    b64 .= "PBALAJuhfB9Gq77V0YnkkOgPYd+OftmnHUKgCb69wYcyqWuVzSD4Qx/42FcKfmKtj4WUY4Bvby5IpovA9x2wvAV8Ecgbqo+phAI/sTYzJ2zzh22TKfDhdkMe"
    b64 .= "6y8bfMFugm+fJqBMA3xsRoCfxKm9vT2XHTGwt7KehWQyrJ5zkIVtXYS9L8V5C/Yi0TCwx/xEY29lJ5MQOZTZGZpf1lxNkd8A33YkpWSiZgfbQc2P8sg1+shi"
    b64 .= "oG+1v5D9pegn1qCWkuki9E8mNK87MmaHW7bRFyRt9BNLTSZYSWu+afMDi3+K/Cb6loKWkomijz0R6Ech24qzXS6yGOhbHn8h+2ug7+g+SroI/ZOp0ivRd1Oi"
    b64 .= "UKVEGO+kTryjMiSMdxLD7NgBxxQlmuhbClpKJoq+Sqj4QR6/qGOjrxIsHUoljstVKRdhcgIelYSR7YZTAc/JtOyV6Lu5WKhyMYm+Y/VVaibQTwf5kMabljud"
    b64 .= "okQTfWvll5KJoq8yOdbO0N2Ensu+no93VKpHwHfiHZX8XQD+yXTwleC7OSDbNGIOVZn91AFfpYQC/DijsWZgmZQpCjSxtzexJBPFXiWQXPMTOC527I5KKDVk"
    b64 .= "9kpdyAEZdseJd1TSeQH4b0pDz0f9buYZupmnJJHME0k085QkCqWbeUpZJPOUJJJ5SpKbebLdXfuMKcrJJS1yXeoVe8dcLKQ/ert8jCR6b8OavYlikfvEU6TE"
    b64 .= "7IT8ZWQHeLJUH/jNkDTkJxwff//lL7C5V8zC/K/njrDmWIvcF3EoS9mYc1+Ebb1eCuFZ7eGCYB/OuGRlH84hU5TLFD61T0Elh07hgyTUEV1mL2zZLJ0Z21iU"
    b64 .= "konsmiIpZudxLyPPyd5cctCtcbu7Cy+THc1JJtrHUyk8mLz/i0pjvkdVWpDOqrRgIYdwvHtwGgKWSl8stO2oZKKajYdSbOI3I67aUVDMokCqtncGRCVy0QMl"
    b64 .= "63lcyrZcxfYkhKdsw3nFVhkhuftl36WEABgdlrpMKUnEUCIp05fPSkmiWKk0T8qaS1n0Xh1yGVmco3kqi3PuI3pytmuYTkzhqJ7hMRTRGMd0ShZtOvHMSZhO"
    b64 .= "y4yUEZZS0ASJmM4oAv2KpH7ZXhtFUKOJ2Zs6Nl3KZlzd8qRcb9MtkWkYRpNdNzDu6UYqC9O6hSSqWyiK6haSKEwqj9K6pfImdcApWyROWJI8TtiTASEY1zlR"
    b64 .= "i0RCkGnlHyOJ7ohLEoUEK5KDEimLxCWyItkRlyS63FTqou6YSS4PJJ605LqQiDDdgETlK1pLVIKi1xVWpJAgiUKiMg6tJUiikKiEQkOi0gfH3niShQsgOW+Z"
    b64 .= "8cCHKoZKHDQKKlPQKGBFigKSKAoq9tcoqFhfrxUk0bWi4ngHBU/Ufg2ri+c81OoK0lnvLliod0c5YpfFuf+tSuXgZxDIMbdHrS4ErFF20uoKfurRbcoSZbp3"
    b64 .= "ayFWe9U502VvA7hUGAL1o4FtgiWT1o4JkuD4WamV5BJOy95Nl6XEGiMJdlz4LdgIbnVFIXzH8C0viAW+e8xz2bru0MIlLSWJ+wTzYv2Vwv5xLE5R3Pt/7M3K"
    b64 .= "NRKLMRckX3zRe2xwaflKLYgoyTOGVwRJ5yzVmD3EYTeGnUiCXT16F0qgfPhuCB68vVuUeFEnniPtquaBP2A7dtb1M3tgBg9PRjeKLJ7aTcO8KCFDh37YJVFa"
    b64 .= "lOAjfSUJlHC7Y9cJQFrglRYOoB1+JOb0IIASDq1TkkEJV36nJIQSfsPAKYmghAcRTkkMJdwsOSUwHthZ9ow0BAxgeftKhlDCl68lbZwXcBfYrTHLC7il69IX"
    b64 .= "eQHXcF06XLAs2PVWT0lWwHVsT58C6FPg69M0ACQDX51FUsBrCE+vsmLpbwMQEUbTGvcsLeBqv0dSWix99FlcwFMZD05JAW84XPpdPCjGYBE944aS0ltyB0nq"
    b64 .= "nYgyHe0GrYPE3qfdoFsn6oAGQVLhqwN6D47P0+sogR741xfMVuSdLUh9WGLpkxaBNH8PYIbhLYenDuxB3cH+kU9fQO/hFpmvDjxy9c2Nfv3qrHzARryocJCG"
    b64 .= "2fG2DxdzC3Zh2qMzUMJuQPtWRQCrwt+3AKT5SuBCL0jzloQFPPnz4Vzc+VAeRwU8LvPNfwFP5zzjgMfCXjlpAW95PKNLigmfj7623vCG+hFe77fbNXtCXe9b"
    b64 .= "9liZxYXfDvC8eV9P6j3+CQAm8NBs9+0/DvxFfeexbrbfocbqaQIvjKtGPJdmXPAI+5dV87DdHztP8HKaPT5OgiALgkEIj6rCQQwnId1OI94re8vgzTWvZVUD"
    b64 .= "R/mpbuFd8onCR/gjAhW8iYPHzvAaLB2kcPEbIqQkz6Dmpq6hl/5C7DW8JX8+dA6rQ9V83H4HAFj8KV56w/upDgwYRsr/oMBt91A3bbPatjCQgr1eb5b3woOr"
    b64 .= "P38w+h8AAAD//wMAUEsDBBQABgAIAAAAIQB1ro+8aQcAAAMhAAATAAAAeGwvdGhlbWUvdGhlbWUxLnhtbOxZ3YscNxJ/P7j/QfT7eL6652PxOMynN/aubbxj"
    b64 .= "hzxqZzTT8qpbg6TZ9RAMweHgAuHgIAl5CeQtDyFc4AIX7uX+GIPNne/+hyupe6alHU127ayPXNhd2J3W/KpUqir9VF26+d7ThKFTIiTlaSeo3qgEiKQTPqXp"
    b64 .= "vBM8Go9KrQBJhdMpZjwlnWBFZPDerd//7ibeUzFJCAL5VO7hThArtdgrl+UEhrG8wRckhe9mXCRYwaOYl6cCn4HehJVrlUqjnGCaBijFCai9P5vRCUG1SrWO"
    b64 .= "SvCvVkP/+cNnr7/9Y3BrPdOQwXSpknpgwsSRnofsFDdy05OqRsuV7DOBTjHrBGDAlJ+NyVMVIIalgi86QcX8BOVbN8t4LxdiaoesJTcyP7lcLjA9qZk5xfx4"
    b64 .= "M2kYRmGju9FvAExt44bNYWPY2OgzADyZwKozW1ydzVo/zLEWKPvo0T1oDupVB2/pr2/Z3I30r4M3oEx/uIUfjfrgRQdvQBk+2sJHvXZv4Oo3oAzf2MI3K91B"
    b64 .= "2HT0G1DMaHqyha5EjXp/vdoNZMbZvhfejsJRs5YrL1CQDZtM01PMeKouk3cJfsLFCMBaiGFFU6RWCzLDE0j1Pmb0WFB0QOcxJOECp1zCcKVWGVXq8Ff/huaT"
    b64 .= "iS7eI9iS1jaCVXJrSNuG5ETQheoEd0BrYEFe/vTTi+c/vnj+txeffPLi+V/yuY0qR24fp3Nb7vW3f/731x+jf/31m9eff5FNfR4vbfyr7z999fd//Jx6WHHh"
    b64 .= "ipdf/vDqxx9efvWnf373uUd7V+BjGz6mCZHoHjlDD3kCC/TYT47Fm0mMY0wdCRyDbo/qoYod4L0VZj5cj7gufCyAcXzA28snjq1HsVgq6pn5bpw4wEPOWY8L"
    b64 .= "rwPu6rksD4+X6dw/uVjauIcYn/rm7uPUCfBwuQDapT6V/Zg4Zj5gOFV4TlKikP6OnxDiWd2HlDp+PaQTwSWfKfQhRT1MvS4Z02MnkQqhfZpAXFY+AyHUjm8O"
    b64 .= "H6MeZ75VD8ipi4RtgZnH+DFhjhtv46XCiU/lGCfMdvgBVrHPyKOVmNi4oVQQ6TlhHA2nREqfzH0B67WCfhcYxh/2Q7ZKXKRQ9MSn8wBzbiMH/KQf42ThtZmm"
    b64 .= "sY19X55AimL0gCsf/JC7O0Q/QxxwujPcjylxwn0xETwCcrVNKhJEf7MUnljeJtzdjys2w8THMl2ROOzaFdSbHb3l3EntA0IYPsNTQtCj9z0W9PjC8Xlh9J0Y"
    b64 .= "WGWf+BLrDnZzVT+nRBJkapxtijyg0knZIzLnO+w5XJ0jnhVOEyx2ab4HUXdSF045L5XeZ5MTG3iPQo0I+eJ1yn0JOqzkHu7S+iDGztmln6U/X1fCid9l9hjs"
    b64 .= "yydvui9BhryxDBD7pX0zxsyZoEiYMYYCw0e3IOKEvxDR56oRW3rlZu6mLcIARZJT7yQ0vbD4OVf2RP+bssdfwFxBweNX/EtKnV2Usn+uwNmF+z8sawZ4mT4g"
    b64 .= "cJJsc9Z1VXNd1QS/+apm116+rmWua5nrWsb39vVOapmifIHKpuj4mP5Pcqn2z4wydqRWjBxI0wGS8HYzHcGgaVOZvuWmNbiI4WPeeHJwc4GNDBJcfUBVfBTj"
    b64 .= "BbSJqqaxOZe56rlECy6he2SGTe+VnNNtelDL5JBPsw5otaq7nZk7JVbFeCXajEPHSmXoRrPo6m3Umz7p3HRi1wZo2TcxwprMNaLuMaK5HoSI/JwRZmVXYkXb"
    b64 .= "Y0VLq1+Hah3FjSvAtE1U4PUbwUt7J4jCrLMMjTko1ac6TlmTeR1dHZwrjfQuZzI7A6DcXmdAEem2tnXn8vTqslS7RKQdI6x0c42w0jCGl+I8O+1W/FXGul2E"
    b64 .= "1DFPu2K9Gwozmq13EWtNKOe4gaU2U7AUnXWCRj2Ca5gJXnSCGXSP4WOygNyR+g0Msznc00yUyDb82zDLQkg1wDLOHG5IJ2ODhCoiEKNJJ9DL32QDSw2HGNuq"
    b64 .= "NSCEX61xbaCVX5txEHQ3yGQ2IxNlh90a0Z7OHoHhM67wfmvE3x6sJfkSwn0UT8/QMVuKhxhSLGpWtQOnVMIlQjXz5pTCDdmGyIr8O3cw5bRrX1GZHMrGMVvE"
    b64 .= "OD9RbDLP4IZEN+aYp40PrKd8zeDQbRcez/UB+4tP3YuPau05izSLM9NhFX1q+sn03R3yllXFIepYlVG3eb+WBde111wHieo9JS44dS9xIFimFZM5pmmLt2lY"
    b64 .= "c3Y+6pp2hQWB5YnGDr9tzgivJ9725Ae581mrD4h1jWkS39yx2zff/PgJkMcA7hKXTEkTSrjLFhiKvuxmMqMN2CJPVV4jwie0FLQTfFSJumG/FvVLlVY0LIX1"
    b64 .= "sFJqRd16qRtF9eowqlYGvdozOFhUnFSj7H5/BNcZbJXf8pvxrZv+ZH1jc2PCkzI3N/llY7i56a/WLrrpH+ub/ABRIKCPGrVRu97uNUrtendUCge9Vqndb/RK"
    b64 .= "g0a/ORgN+lGrPXoWoFMDDrv1ftgYtkqNar9fChsVvZRWu9QMa7Vu2Oy2hmH3WV7SgBcyKsn9Aq42Nt76LwAAAP//AwBQSwMEFAAGAAgAAAAhAEGyC4A8CgAA"
    b64 .= "S3kAAA0AAAB4bC9zdHlsZXMueG1s7F1bj+RGFX5H4j9YXoESRI+vfZt0d8jsbEOkBEXsIIGSaOXpds9Y60tjuzc9QUh54IXHCBAvuxIPkeCRCIR4yC/KTP4D"
    b64 .= "p8q3crfdLnt8KSNeZmy3XfXVqXOrU6eqZu/uLZN7pbue4dhzXjoTeU63V87asG/m/C+vloMJz3m+Zq8107H1OX+ne/y7i+9/b+b5d6b+/FbXfQ6KsL05f+v7"
    b64 .= "23NB8Fa3uqV5Z85Wt+GXjeNamg+37o3gbV1dW3voI8sUZFEcCZZm2HxQwrm1oinE0tyXu+1g5VhbzTeuDdPw73BZPGetzt+/sR1XuzYB6l5StRW3l0auzO3d"
    b64 .= "qBL89Kgey1i5juds/DMoV3A2G2OlH8OdClNBWyUlQcnVSpKGgiin2r53K5akCq7+ykDdxy9m9s5aWr7HrZyd7c95NX7EBb+8v4Y+Ho94LuiVp84a6PTirR9x"
    b64 .= "T3785In44u130PUnb+G7T4K7H/5m5/jvDIJ/+I2fvHibF6K6UgWP0wX/VLd1VzODT7/9+l/BRc63wGckqAjQx7/Q15/GiHK+naa/Fc/EH6A3hZAci9nGsROq"
    b64 .= "SDL0IOKN85e285m9RL8BWYBW6LXFzPuce6WZ8ERChawc03E5H3gaSIWf2JqlB2/c/+3LhzdfcN/+86/3f/ozenmjWYZ5F/yo4K9vNdcDEQkKlKfoGRaQsATL"
    b64 .= "AHbFWIO6g7/X6K0QhSwnKAx7re916MMJJkSM42e//u4vX93/8fX9m28e3vznw0MkQTsykAhkpVGFB2VXa2PLJbPRVZLaFcPELNsZgjyWzRacWhiWrBJkmgFZ"
    b64 .= "DRigXf0gjVhiujwNVb+mxBrGA5VrmGZs8EZIicODxQx8A1937SXccOH11d0WVLgNbkygcPF7BW/fuNqdJA/pP/Ac01gjFDdPScMhohKuw2cxkUZYXAUCKxit"
    b64 .= "AFEBrpxqwLL7BrL84tlwOp2OFGU8Hk8mI3kywW1oHcFUmUxH8nQiiWpbCNSEBmOgwUQaTSaTqapIqoqVRBka4M4AJrt23DX4yLFfNYEeDp4tZqa+8aFzXePm"
    b64 .= "Fv33nS3qasf3wZFczNaGduPYmonckegL8ktwrsGPnvOWvjZ2FhQb+BuHLIIqCeuIvvBvwXPOex+jwWAoKwDYEeroi7WzAz86t4qgifQtPImXaF9Aw/KwSxCb"
    b64 .= "FkpFUp8sPoPQBX3fFKEpSXzMSj1pX5qROgKdoxkoad9011PqkFihdQz7QL0yQsQC8U3kp2kyNmZDmDJoTVExktR+Kn36vq9qX2uWtkeSu6C9zVnZirjZUqFU"
    b64 .= "PJ5Bw5P2gtZYtSxotWBm2E3vV/s6dsMaHzyVGIUwNOTrfux0pB9rZeumx55UbFVWPz7WULOgrMub6UZQU7vojYYdGhf4ssq10wjPkcTXhKYuB60j4rQ0/GAi"
    b64 .= "uNcRv7bsgDbE19XDDjX3ffNhh1rNK1VhufHoAtoxOmZiBHVpM9xX3L2MkJf31bq12OV9teiLfpl2ZvqlQS+akZ75fwvRLHZ6ErtT49t4vOZ/u3UNxnXaH1KH"
    b64 .= "+ROQjrHSTfM5ypv41SbOyVAgUWG/IdJRIZMZpTeilFd0Cdk+4WWQfhHcLGaaadzYlm5Djqbu+sYKZX6u4FYP0jL3m4Niw/TZoGDINckpmNO2W/MO5Zbi6oM7"
    b64 .= "wJDcXeCckuT+vQhI8ugj1/H1lY9Ts0VoX1msOC+WVaQC2YtBnxLdKYnDSh3K7TdN92xQg8STXYyyh8v2DsGgw4SPFJ5LGBRuovakawvvMENFSCKGiu4JhkrD"
    b64 .= "u3Vc43PgTILVqzB/IehDEnUEmoLOIMdM0ZkCMlC/f6wRg2aENaQxXnYQqEhqfv75zrrW3SVe2ILWBNQomnQ2KJs94GmiOSTQ/af4owVlQWWAD0A2oLMIGKiz"
    b64 .= "s/2Ak7RqABRhmQtBwXIVwpl4lLbHuUg8pbLvCGPofFGCpBAFpUC7tysKaPFVKR58lGNRuraA1ZoVQ0LRwmWiswBsL0xaCjSIb7ZDyJS3k4JcYBrQmonErLXi"
    b64 .= "VWZbYZDbDFc4UoCdW+HUSJDg6ZQdhuV7J/mDmrx0ngGhs/MQxWOKR9qVCsPlxolEjmxK2bpsM5KSGuC7HowRUpDVDjFzn7na9krfQ/wDrz8VjiIpFDRX4B3G"
    b64 .= "TAKhqiQirpSiO6yDTtuEBnVVHSyf2xCGeT4Xc5dMD/HWk3yeD5q1SA8hnCTolG3LFc5Huay5NFKY81tQ+DcMMec52on9B2rhYRyNLmjB6ZKJHibAg1OQ+FzV"
    b64 .= "wDfpPxZbFRAkhvqkqhNCz07BFEMzMeBiasOK916IQClvJE8cVNbCxFhVhgqI2t1vTP+U4nUaxlGPYtyM6M5U2DiXW47CGYx7gblWgN2BTy7tYw88srppNdlB"
    b64 .= "iKPKyJwNUSUcBbTBExsB9GzvJeWeFoQTK/lYVe15f5zaHMc/HVdgb1iOtx47PY9XyZp0oCkomoK3MAsTHehHFR20BW81d9QtKTFVCiaFq0dIKdzXYC+8AoCx"
    b64 .= "Isme6u0eYHMU9G5dw3555SyN/DgeVRxcOYqJVRy4HIWdORqMFNY3JmIrcXEKQImQs4JIiSe7WkFEE5SPETHi6FFglllzTmkw92/yAwW4+jZhI/eRnVkLy9Kw"
    b64 .= "M8PhdiKQk3K65X4kKaYxH/ncHY/DaXiDtTQUCswKa/zcor9VeQK0TResMsiUc40QZ4VfioZQNQz8ygV3yWFVLuiCYVXboGnErIc5IEqcgMRMKLTNoEA9gpc7"
    b64 .= "uVJXaKDZLI6eJBek062Ym2wbE4G53HjukQPf0qRP5azp/NyffvhuqViiXKCg682rqJriloIMRxe0uFCjlnlwmWF9kjuJyRo3S6Q6IezL6fV/rGuTPEOJtEx7"
    b64 .= "y5GKuZzw/ZEAZnrVcLLCAebG5mPRdjMZy3LKhrbzm3IUcuxtU46VT3+b0l5+y2MYLHtglDZirYp3UZZtrhJq1dRmoqTRO8loPhqx9ZbDlX6o0HZnMKsPSSkk"
    b64 .= "8WgWk5F0PxolEkcqotlFNrDTZG7VNTHa5AKmLvPna1kNpHY4o1fPcqYeTpXBoUkMr8qtGhGvedklXZS+sTyiqg5RExmSOZ5mBBHv+gP7/BCbOKW2cIo3BeLQ"
    b64 .= "MXpz/v4fX9//+/cPr/8ecSFaoLIzTDjmDO3zg081O/zm4Q/ffPfla+5j8VNiHR7xUXBiXrSHVFgRfPHw1RcErxMf4NPbkv2KAPx6n+w8hX/10ZmzeE+quDmg"
    b64 .= "rdb6RtuZ/lX845xPrj/ER35Be8K3PjJeOT4uYs4n1x+gHdmCQ/5gMeUHHuzOBv+5nWvM+d8+uxhPL58t5cFEvJgMVEUfDqbDi8vBUH16cXm5nIqy+PR30CZ0"
    b64 .= "QO85nHn6iHNv8UG9sBeWpJ57JpyO64aNDcE/T57NeeImgI/PzwPYJPapPBLfG0riYKmI0kAdaZPBZKQMB8uhJF+O1Itnw+WQwD6seD6uKEhScNIuAj889w1L"
    b64 .= "Nw076quoh8in0Elwe6IRQtQTQnIK8uK/AAAA//8DAFBLAwQUAAYACAAAACEAOX/vpycFAAB4FwAAFAAAAHhsL3NoYXJlZFN0cmluZ3MueG1stFhRTxpZFH43"
    b64 .= "8T/czFObWBFMrRqg2TVpusk28aH7sI8sjpUEBpYZTd0nlNHgglFWKaADgQ0tssFkxNGMifuH5p75D3vuXLrVNdjZXjVGZGDOnHPud77znRN++T6VJGtyVk2k"
    b64 .= "lYgUnJySiKzE00sJ5V1E+untq2ezElG1mLIUS6YVOSKty6r0Mjo+FlZVjeC9ihqRVjQtMx8IqPEVORVTJ9MZWcFPltPZVEzDt9l3ATWTlWNL6oosa6lkIDQ1"
    b64 .= "NRNIxRKKROLpVUWLSLPTEllVEr+uygv8wswLKRpWE9GwFn3i2AWotGnxBAydzBM43n8aDmjRcGYFPdIS8cUsWU4r2g9LEQnNaOsZdFNJL6SVYVhSIBoOMFvc"
    b64 .= "nnPRJ4Re6iI2YLMPRz1oXENzX8hO0XBMIU/opkUIVE+FMmIX0EalLRRJt+x+2KGlHOQ3hOxUt2Bg0b+2hAIamNAyqNmjg4qQM9sl51wMKIZO+/YEcQY92uoQ"
    b64 .= "au6R8THobiCIEUOObRLo6tAsi0X7N7RNNEevxHy1GuT2j2DwwUmMjsECrIZjjfQt5KNo/w8J+LH3NRLwYwNqBdg076kbX0a6ZYIZuq/8/JjBo3fOW6NQ5MuR"
    b64 .= "lg7Hh85VCbo5ETu0eIV27uFXX+EUMBwhwEB1i/YtuDzE+rqnLnxhD+8H42Rk0/FjI4SlYLTcWoWe64R3D7emu/WeSKrdoxI0ahMMP2gSScbUadHCq4QenAlh"
    b64 .= "wSdriT7HGXyduXzBpX/t/lHAmobmFh7WBHIsUqubz8GRBbUNvCTsqSAaOQ2ObrE+omRqa17NxOIob1BOqXJ2TZaiZBqRdRvrQ3wRlAaCwoD+J6/jY+SB8/pM"
    b64 .= "CKYNi3YL7u82VPepXaKf+nTXhIYlXlOCjAHVPv2kw6BFaH4HZQgmzWv1HhoZFAkUDdA7/OCIY+Vo62R4jMStlbGqWRVDsYPfE4kmNBWacSt1uqXTPZ3gf87F"
    b64 .= "vmPvQLHxBMU05LEt5zBtni55/d3CwiL69nTo1b9+sPLBpoD3PZwrIeYLqh/2yry7zH2J+zGeh3GD0abnFxgIywOGzgRTO0dQwaNC41T6GE/mD6PdJlx23O0L"
    b64 .= "t9JDF1D+Ec5Nd8KGS6ET58C6caz80DE+bKhcsQxFGbYK7NWPm/bPx+yYBjY+t37Iz4FnwC098qFDw2atFllir44UQeihST/at8oAuzIrg8eBPM4g06yOR0Lg"
    b64 .= "gUsMpx0W8pVFD4QwxCEDzY9cWrQqjIjYO/L92x85bGG7hFc8Kpu7Z1jz1bwPDNo+dfMjZyBfRoodunvo7l4L9ZP8Bk6vdLMuKIGHpEZ4hTHIb/aJaJo4XXGe"
    b64 .= "8lCLFBIMCuYeWjpzz5tHyfPngtYccx/0M9Bt+BOH+FNWe62R6xFfM0mzTMvoXhmqqObQVVbMQt3d64B3kP0gOB7JcS9ED6nXZhxWvBKKvGbTJgoLC9pn1BSj"
    b64 .= "h4ZJxaZ5hjlkD6jbZFYoOVm2IGQiBzUEmfXyE8Br7HcR//yCmz/1N7IWS0akUIjtAePpZDpLEsqS/F7GfeEsu5Z9hdtD/qXXP7vVDrInxc1ew37DPl2OpRLJ"
    b64 .= "df5x0DOxEsuq8vCGYGjOWy96j9OiOPkSVFpY+NApcxq9q869WeCmOmcuf+Myc24yOIkKhmAh4+xDvhSzW6/h5OMJu1uLJmigmDN0t2J8FiBc5OOtbHoSos+K"
    b64 .= "zlQvtotjoaoPOmdCRX4jF2KOYALhQ5nz9wTBHRtKZUblTMB/O24DuDmP/gMAAP//AwBQSwMEFAAGAAgAAAAhADttMkvBAAAAQgEAACMAAAB4bC93b3Jrc2hl"
    b64 .= "ZXRzL19yZWxzL3NoZWV0MS54bWwucmVsc4SPwYrCMBRF9wP+Q3h7k9aFDENTNyK4VecDYvraBtuXkPcU/XuzHGXA5eVwz+U2m/s8qRtmDpEs1LoCheRjF2iw"
    b64 .= "8HvaLb9BsTjq3BQJLTyQYdMuvpoDTk5KiceQWBULsYVRJP0Yw37E2bGOCamQPubZSYl5MMn5ixvQrKpqbfJfB7QvTrXvLOR9V4M6PVJZ/uyOfR88bqO/zkjy"
    b64 .= "z4RJOZBgPqJIOchF7fKAYkHrd/aea30OBKZtzMvz9gkAAP//AwBQSwMEFAAGAAgAAAAhADEkBJJDBAAAXBMAACcAAAB4bC9wcmludGVyU2V0dGluZ3MvcHJp"
    b64 .= "bnRlclNldHRpbmdzMS5iaW7sV0tvHEUQrvq6t6f3vd5dO3bix3gTvwJ27MQJDuSxyeZhAwkhkBAgQAxjCSRkSzxukViQOOSGOOY3QOCGIvlCTj5x44bChR+B"
    b64 .= "hNBSPTO21w5Yix1MrKRarZnunqr6uurrx9z6uX3pt3s3f7r5wzB9QJdplE7RGbpKPtXoEB2lg3SERuifhXWf+oXqRfUrE1OSbqcnbSBvHl0D5ElSWWxObmBj"
    b64 .= "s0POOkIP0XO9ndrs/MK8dHZ3xCOi4HQShuhP/V2SbhT1rVKNZmmeFqT6dJ7m5DlHH0ks3pP2JfqQPqWP5e0KnZPo+DQjZb04DA2P6Lq6IK8csAIrpZGACZjl"
    b64 .= "Pa8L4tNrbliV5BSnkUEWOeQVpdwoFEI1eLBIOkOuh90gxA5rTqTEpgdPefKh9cVz+gFFKgechSVSUrXUhG98z6dsaDB2wJRbto8EG133dNXqKuVdr/WV9fUa"
    b64 .= "R+I457FVVIjUHBY2LF22mAS1CQoqBmx9KCo5uLqibIXmAonHqiMYiAaSSEHmrrKc47wqoI2LXOIy2tGBXehUXdiNPehGD3rRBx/9qGAv9mEAgxjCMEawH0/x"
    b64 .= "0zzKY3yAx3mCD/IhnuTDfISfwRQfxbN4DsdwHCdwElWc4tOo8RlbP4tzOI9pzOB5vIAXcQEX8RIugeAwmjD8uiIgXfx1SgtIXc2qnMpzgdtUESWUOUaJEKXu"
    b64 .= "1j26V/cZQckV3ssxSh7mEd7PghKjwVhwIBjHGpQ8hRClOsbH+QSf5CrHKHHWrIDUzSBfxmVbeQWv4gqu4jVcw+t4wzb4TVzHW3gb7/ANnlXvglTEwNUMccg1"
    b64 .= "znAYbzeTKN6m3XSYXabT6/J28x7u5h7u5T4VrEyFywNcHuTyEJdJ6GD7YduU/ZwSMQdc/kkICeGpLWhbiEiuhP0qocIwMtmI9yxdtt8Yz1iTNCmTNhmTNY77"
    b64 .= "kn8UTUmRMF4sZSULtitaEEbJWpXciD+36qanyHcrWEtNSpkUct9Ok+xSUXWkf1/aE19uPMr4Qvan72VldXY6e0G4gYhVZzgvTSGzK07EXChfueYn3y7ejdub"
    b64 .= "engEZxdLLWl/RnRxYX6OJg6PzdRqrTt8uHpgiYZs5jtGXKKSUhuNnYP5P0b6tdgfv0OLW3GzVf3pBxfSrJyvm5N6vb6ieE/4GYsnFw9PVrGcxq3J+J3fF4vf"
    b64 .= "+LTvx/bW1uQ6syuet4VqNuN2LLlZZWSHkj3MTVbE0h8NV4iXIjyJsF+2mqQIWLa3DUSWd7DxF9syt0fCSbTLRUGs132HqYUMP1wSyBkROy03xST0YaMBd7j9"
    b64 .= "e6muUym7U+7vb85byYXY3EFnxeND7W2dqSPWfbWGpY4UzdXhcdetZQ66MdcmkutLWN378i3sSZ4epQgkouu3O2mZlKTVNv1i5N1PEA/wIA/FP0Ed1Fp5kuTH"
    b64 .= "PgLyJ/6/xCA+tVZvkptEwdSQEslfAAAA//8DAFBLAwQUAAYACAAAACEANNHAS+8AAAA7AgAAEAAAAHhsL2NhbGNDaGFpbi54bWx0kV1OwzAQhN+RuIO179RJ"
    b64 .= "UypAcSqVxOIAcADLWZpI/olsC8HtMahOqElfLOXz7OxkXB8+tSIf6PxoDYNyUwBBI20/mhODt1d+9wDEB2F6oaxBBl/o4dDc3tRSKPk8iNGQ6GA8gyGE6YlS"
    b64 .= "LwfUwm/shCbevFunRYif7kT95FD0fkAMWtFtUeypjgbQ1JI4BryKy8cYAoj6OemZH8uZxzUL59X2rE9KXu0y0l2dfcyUx/vcbBm9jLNfTdlekfNdSp9SdmkT"
    b64 .= "ufiddh2/zL5pvl0P0CU8t5GDtozV/ha8VJuT7p+G/yV0fvbmGwAA//8DAFBLAwQUAAYACAAAACEAbaFuhF4BAABeAgAAEQAIAWRvY1Byb3BzL2NvcmUueG1s"
    b64 .= "IKIEASigAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAfJJLTsMw"
    b64 .= "FEXnSOwh8jyxk34oVpJKfDoCCdFWIGaW/dpGJE5kG9IugD0wYQOMGbAnYA84SRtSgRja9/r4+MnheJ2lziMoneQyQr5HkAOS5yKRywjNZxN3hBxtmBQszSVE"
    b64 .= "aAMajePDg5AXlOcKrlRegDIJaMeSpKa8iNDKmIJirPkKMqY925A2XOQqY8Yu1RIXjN+zJeCAkCHOwDDBDMMV0C1aItoiBW+RxYNKa4DgGFLIQBqNfc/HP10D"
    b64 .= "KtN/HqiTTjNLzKawb9rqdtmCN2HbXuukLZZl6ZW9WsP6+/j28mJaP9VNZDUrDigOBadcATO5iufT8+sQdzaq4aVMm0s750UC4mQTf768fbw+fT2/h/h3aGG1"
    b64 .= "e0ME4Vgb2rjvkpve6dlsguKABIHrE5cMZuSI9gntBXfV3XvnK7tmI9sa/E8cuuTYDfwZGdD+iPr9DnEHiGvv/R8RfwMAAP//AwBQSwMEFAAGAAgAAAAhAI48"
    b64 .= "U2jfAQAAuQMAABAACAFkb2NQcm9wcy9hcHAueG1sIKIEASigAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAApFO/b9QwFN6R+B+C955zparQyXFVXUEdQJx0166VcV7uLBLbst3ojgmkY6EMDEUMPSQmunRCFYK/Ken/gJO0aY4i"
    b64 .= "Btjej0+fv/e9Z7Izz9IgB2OFkhHq90IUgOQqFnIaoYPJk41HKLCOyZilSkKEFmDRDr1/j4yM0mCcABt4CmkjNHNODzC2fAYZsz3flr6TKJMx51MzxSpJBIc9"
    b64 .= "xY8zkA5vhuE2hrkDGUO8oVtC1DAOcvevpLHilT57OFloL5iSXa1TwZnzU9JnghtlVeKCx3MOKcHdJvHqxsCPjXALGhLcTcmYsxSGnpgmLLVA8G2B7AOrTBsx"
    b64 .= "YSwluRvkwJ0ygRWvvG1bKHjBLFRyIpQzI5h0XlYFa5I6TrV1hpZn76/eXJQnq6t3Pwj2kKZch110NxZbtF8DfPBX4PUTny+Lr8ugPH9dfvlYfFgFxbfTcrX8"
    b64 .= "/9cquc3gXsa6JRPhUrDPkxEz7g8ObXYdqlU2/lwL/vS2uLgsv5+W58vi55rQ1qByHfNgZIR0R7sG2J256tV4hb9pGqpMM7nwjTZ6KuRLe6Anao85uFn7epGM"
    b64 .= "Z8xA7C+lPYu2QPb9xk1akQxnTE4hvsHcbVRHetj8RNrf7oUPQ39/nRrBt3+O/gIAAP//AwBQSwECLQAUAAYACAAAACEAdDZapnoBAACEBQAAEwAAAAAAAAAA"
    b64 .= "AAAAAAAAAAAAW0NvbnRlbnRfVHlwZXNdLnhtbFBLAQItABQABgAIAAAAIQC1VTAj9AAAAEwCAAALAAAAAAAAAAAAAAAAALMDAABfcmVscy8ucmVsc1BLAQIt"
    b64 .= "ABQABgAIAAAAIQCRhdoPrwMAAJEIAAAPAAAAAAAAAAAAAAAAANgGAAB4bC93b3JrYm9vay54bWxQSwECLQAUAAYACAAAACEAkgeU7AQBAAA/AwAAGgAAAAAA"
    b64 .= "AAAAAAAAAAC0CgAAeGwvX3JlbHMvd29ya2Jvb2sueG1sLnJlbHNQSwECLQAUAAYACAAAACEAvZ1tUf4OAABDQQAAGAAAAAAAAAAAAAAAAAD4DAAAeGwvd29y"
    b64 .= "a3NoZWV0cy9zaGVldDEueG1sUEsBAi0AFAAGAAgAAAAhAHWuj7xpBwAAAyEAABMAAAAAAAAAAAAAAAAALBwAAHhsL3RoZW1lL3RoZW1lMS54bWxQSwECLQAU"
    b64 .= "AAYACAAAACEAQbILgDwKAABLeQAADQAAAAAAAAAAAAAAAADGIwAAeGwvc3R5bGVzLnhtbFBLAQItABQABgAIAAAAIQA5f++nJwUAAHgXAAAUAAAAAAAAAAAA"
    b64 .= "AAAAAC0uAAB4bC9zaGFyZWRTdHJpbmdzLnhtbFBLAQItABQABgAIAAAAIQA7bTJLwQAAAEIBAAAjAAAAAAAAAAAAAAAAAIYzAAB4bC93b3Jrc2hlZXRzL19y"
    b64 .= "ZWxzL3NoZWV0MS54bWwucmVsc1BLAQItABQABgAIAAAAIQAxJASSQwQAAFwTAAAnAAAAAAAAAAAAAAAAAIg0AAB4bC9wcmludGVyU2V0dGluZ3MvcHJpbnRl"
    b64 .= "clNldHRpbmdzMS5iaW5QSwECLQAUAAYACAAAACEANNHAS+8AAAA7AgAAEAAAAAAAAAAAAAAAAAAQOQAAeGwvY2FsY0NoYWluLnhtbFBLAQItABQABgAIAAAA"
    b64 .= "IQBtoW6EXgEAAF4CAAARAAAAAAAAAAAAAAAAAC06AABkb2NQcm9wcy9jb3JlLnhtbFBLAQItABQABgAIAAAAIQCOPFNo3wEAALkDAAAQAAAAAAAAAAAAAAAA"
    b64 .= "AMI8AABkb2NQcm9wcy9hcHAueG1sUEsFBgAAAAANAA0AZAMAANc/AAAAAA=="

    return SSOK_Expense_WorkPublic_WriteBase64File(b64, outputPath, errMsg)
}

SSOK_Expense_WorkPublic_WriteBase64File(b64, outputPath, ByRef errMsg)
{
    errMsg := ""
    size := 0

    if !DllCall("Crypt32.dll\CryptStringToBinaryW"
        , "WStr", b64
        , "UInt", 0
        , "UInt", 1
        , "Ptr", 0
        , "UIntP", size
        , "Ptr", 0
        , "Ptr", 0)
    {
        errMsg := "내장 서식 크기 확인에 실패했습니다."
        return false
    }

    VarSetCapacity(bin, size, 0)

    if !DllCall("Crypt32.dll\CryptStringToBinaryW"
        , "WStr", b64
        , "UInt", 0
        , "UInt", 1
        , "Ptr", &bin
        , "UIntP", size
        , "Ptr", 0
        , "Ptr", 0)
    {
        errMsg := "내장 서식 복원에 실패했습니다."
        return false
    }

    f := FileOpen(outputPath, "w")
    if !IsObject(f)
    {
        errMsg := "내장 서식 파일을 열지 못했습니다."
        return false
    }

    written := f.RawWrite(bin, size)
    f.Close()

    if (written != size || !FileExist(outputPath))
    {
        errMsg := "내장 서식 파일 저장에 실패했습니다."
        return false
    }

    return true
}

SSOK_Expense_WorkPublic_WriteActualOverall(ws, layout, currentMonth, prevCum, currentTotal, noReferenceA := false)
{
    ; 제목
    newTitle := ""
    yearText := SubStr(currentMonth, 1, 4)
    monthText := SubStr(currentMonth, 5, 2) + 0
    orgName := SSOK_Expense_WorkPublic_GetOrgName()

    if (yearText != "" && monthText > 0)
        newTitle := yearText . "년 " . monthText . "월"

    if (orgName != "")
    {
        if RegExMatch(orgName, "중$")
            orgName .= "학교"
        else if RegExMatch(orgName, "초$")
            orgName .= "등학교"

        if (newTitle != "")
            newTitle .= " "
        newTitle .= orgName
    }

    newTitle .= " 업무추진비 집행 내역"

    try ws.Range("A1:I1").Merge
    try ws.Range("A1").Value2 := newTitle

    ; ------------------------------------------------------------
    ; A 공개서식이 없는 경우
    ; 예산액 / 전월까지 실적은 무조건 공란
    ; ------------------------------------------------------------
    if (noReferenceA)
    {
        try ws.Cells(layout.budgetRow, layout.budgetCol).ClearContents()
        try ws.Cells(layout.budgetRow, layout.priorCol).ClearContents()

        ; 혹시 내장서식에 남아 있는 값/수식이 있더라도 다시 한번 빈 값으로 강제
        try ws.Cells(layout.budgetRow, layout.budgetCol).Value2 := ""
        try ws.Cells(layout.budgetRow, layout.priorCol).Value2 := ""

        ; 당월분만 기재
        ws.Cells(layout.budgetRow, layout.currentCol).Value2 := currentTotal

        ; 누계는 당월분만 표시
        try ws.Cells(layout.budgetRow, layout.cumCol).Formula := "=" . ws.Cells(layout.budgetRow, layout.currentCol).Address(false, false)

        ; 예산액이 없으므로 집행률 관련 셀도 모두 공란
        try ws.Cells(layout.ratioRow, layout.budgetCol).ClearContents()
        try ws.Cells(layout.ratioRow, layout.priorCol).ClearContents()
        try ws.Cells(layout.ratioRow, layout.currentCol).ClearContents()
        try ws.Cells(layout.ratioRow, layout.cumCol).ClearContents()

        try ws.Cells(layout.ratioRow, layout.budgetCol).Value2 := ""
        try ws.Cells(layout.ratioRow, layout.priorCol).Value2 := ""
        try ws.Cells(layout.ratioRow, layout.currentCol).Value2 := ""
        try ws.Cells(layout.ratioRow, layout.cumCol).Value2 := ""

        return
    }

    ; ------------------------------------------------------------
    ; A 공개서식이 있는 경우
    ; 예산액은 이미 A 참고값이 들어와 있고,
    ; 전월까지는 전달받은 prevCum 사용
    ; ------------------------------------------------------------
    ws.Cells(layout.budgetRow, layout.priorCol).Value2 := prevCum
    ws.Cells(layout.budgetRow, layout.currentCol).Value2 := currentTotal
    ws.Cells(layout.budgetRow, layout.cumCol).Formula := "="
        . ws.Cells(layout.budgetRow, layout.priorCol).Address(false, false)
        . "+"
        . ws.Cells(layout.budgetRow, layout.currentCol).Address(false, false)

    budgetAmount := SSOK_Expense_WorkPublic_Amount(ws.Cells(layout.budgetRow, layout.budgetCol).Value2)

    if (budgetAmount != "" && budgetAmount > 0)
    {
        try ws.Cells(layout.ratioRow, layout.priorCol).Formula := "="
            . ws.Cells(layout.budgetRow, layout.priorCol).Address(false, false)
            . "/"
            . ws.Cells(layout.budgetRow, layout.budgetCol).Address(false, false)

        try ws.Cells(layout.ratioRow, layout.currentCol).Formula := "="
            . ws.Cells(layout.budgetRow, layout.currentCol).Address(false, false)
            . "/"
            . ws.Cells(layout.budgetRow, layout.budgetCol).Address(false, false)

        try ws.Cells(layout.ratioRow, layout.cumCol).Formula := "="
            . ws.Cells(layout.budgetRow, layout.cumCol).Address(false, false)
            . "/"
            . ws.Cells(layout.budgetRow, layout.budgetCol).Address(false, false)
    }
    else
    {
        try ws.Cells(layout.ratioRow, layout.budgetCol).ClearContents()
        try ws.Cells(layout.ratioRow, layout.priorCol).ClearContents()
        try ws.Cells(layout.ratioRow, layout.currentCol).ClearContents()
        try ws.Cells(layout.ratioRow, layout.cumCol).ClearContents()
    }
}

SSOK_Expense_WorkPublic_ShortDate(dateKey)
{
    if (StrLen(dateKey) < 8)
        return dateKey

    yy := SubStr(dateKey, 3, 2) + 0
    mm := SubStr(dateKey, 5, 2) + 0
    dd := SubStr(dateKey, 7, 2) + 0

    return mm . "/" . dd . "/" . yy
}

SSOK_Expense_WorkPublic_SortActualRows(ByRef rows)
{
    n := rows.Length()
    if (n < 2)
        return

    Loop, % n - 1
    {
        i := A_Index
        minIndex := i

        Loop, % n - i
        {
            j := i + A_Index
            o1 := SSOK_Expense_WorkPublic_ActualCategoryOrder(rows[j].category)
            o2 := SSOK_Expense_WorkPublic_ActualCategoryOrder(rows[minIndex].category)

            if (o1 < o2)
                minIndex := j
            else if (o1 = o2 && rows[j].date < rows[minIndex].date)
                minIndex := j
        }

        if (minIndex != i)
        {
            temp := rows[i]
            rows[i] := rows[minIndex]
            rows[minIndex] := temp
        }
    }
}

SSOK_Expense_WorkPublic_ActualCategoryOrder(cat)
{
    if (cat = "회의비")
        return 1
    if (cat = "위문격려")
        return 2
    if (cat = "경조사비")
        return 3
    return 4
}

SSOK_Expense_WorkPublic_ActualCategoryDisplay(cat)
{
    if (cat = "회의비")
        return "회의비"
    if (cat = "위문격려")
        return "위문, 격려 및 직원사기 진작"
    if (cat = "경조사비")
        return "경조사비"
    return "물품구입비, 기타운영비 등"
}


SSOK_Expense_WorkPublic_ReadSource(wb, ByRef rows, ByRef info, ByRef errMsg)
{
    rows := []
    info := ""
    errMsg := ""

    sheetCount := wb.Worksheets.Count

    Loop, %sheetCount%
    {
        ws := wb.Worksheets(A_Index)

        if !SSOK_Expense_WorkPublic_FindSourceColumns(ws, headerRow, cols)
            continue

        used := ws.UsedRange
        lastRow := used.Row + used.Rows.Count - 1
        currentMonth := ""

        Loop, % lastRow - headerRow
        {
            r := headerRow + A_Index

            dateKey := SSOK_Expense_WorkPublic_DateKey(ws.Cells(r, cols.date).Value2)
            if (dateKey = "")
                continue

            amount := SSOK_Expense_WorkPublic_Amount(ws.Cells(r, cols.amount).Value2)
            if (amount = "" || amount = 0)
                continue

            content := ""
            merchant := ""
            typeText := ""

            if (cols.content)
                content := SSOK_Expense_WorkPublic_CellText(ws.Cells(r, cols.content))

            if (cols.merchant)
                merchant := SSOK_Expense_WorkPublic_CellText(ws.Cells(r, cols.merchant))

            if (cols.type)
                typeText := SSOK_Expense_WorkPublic_CellText(ws.Cells(r, cols.type))

            category := SSOK_Expense_WorkPublic_Classify(typeText . " " . content . " " . merchant)

            if (content = "")
                content := merchant

            rows.Push({date:dateKey
                , amount:amount
                , content:content
                , merchant:merchant
                , typeText:typeText
                , category:category})

            ym := SubStr(dateKey,1,6)
            if (currentMonth = "" || ym > currentMonth)
                currentMonth := ym
        }

        if (rows.Length())
        {
            info := {sheetName:ws.Name
                , headerRow:headerRow
                , currentMonth:currentMonth
                , cols:cols}
            return true
        }
    }

    errMsg := "거래처별 실적에서 날짜와 금액 열을 찾지 못했습니다."
    errMsg .= "`n인식하는 날짜 예: 사용일자, 집행일자, 지급일자, 결제일, 승인일자"
    errMsg .= "`n인식하는 금액 예: 사용금액, 집행금액, 지급금액, 지출금액, 원인행위금액"
    return false
}

SSOK_Expense_WorkPublic_FindSourceColumns(ws, ByRef headerRow, ByRef cols)
{
    used := ws.UsedRange
    firstRow := used.Row
    firstCol := used.Column
    maxRows := used.Rows.Count
    maxCols := used.Columns.Count

    if (maxRows > 120)
        maxRows := 120
    if (maxCols > 80)
        maxCols := 80

    Loop, %maxRows%
    {
        r := firstRow + A_Index - 1
        temp := {date:0, amount:0, content:0, merchant:0, type:0}

        Loop, %maxCols%
        {
            c := firstCol + A_Index - 1
            key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            role := SSOK_Expense_WorkPublic_SourceHeaderRole(key)

            if (role = "date" && !temp.date)
                temp.date := c
            else if (role = "amount" && !temp.amount)
                temp.amount := c
            else if (role = "content" && !temp.content)
                temp.content := c
            else if (role = "merchant" && !temp.merchant)
                temp.merchant := c
            else if (role = "type" && !temp.type)
                temp.type := c
        }

        if (temp.date && temp.amount && (temp.content || temp.merchant || temp.type))
        {
            headerRow := r
            cols := temp
            return true
        }
    }

    return false
}

SSOK_Expense_WorkPublic_SourceHeaderRole(key)
{
    if (key = "")
        return ""

    if (InStr(key,"사용일자") || InStr(key,"집행일자") || InStr(key,"지급일자")
        || InStr(key,"결제일") || InStr(key,"승인일자") || InStr(key,"회계일자")
        || InStr(key,"원인행위일자") || key = "일자" || key = "날짜")
        return "date"

    if (InStr(key,"사용금액") || InStr(key,"집행금액") || InStr(key,"지급금액")
        || InStr(key,"지출금액") || InStr(key,"원인행위금액") || InStr(key,"결제금액")
        || InStr(key,"청구금액") || key = "금액")
        return "amount"

    if (InStr(key,"집행내용") || InStr(key,"사용내역") || InStr(key,"집행내역")
        || InStr(key,"지출내용") || InStr(key,"품의제목") || key = "제목"
        || key = "적요" || key = "내용")
        return "content"

    if (InStr(key,"거래처") || InStr(key,"가맹점") || InStr(key,"업체명")
        || InStr(key,"채주") || InStr(key,"상대처"))
        return "merchant"

    if (InStr(key,"집행유형") || InStr(key,"업무추진비유형")
        || key = "유형" || key = "구분")
        return "type"

    return ""
}

SSOK_Expense_WorkPublic_FindTemplateLayout(wb, ByRef errMsg)
{
    errMsg := ""

    Loop, % wb.Worksheets.Count
    {
        ws := wb.Worksheets(A_Index)

        if !SSOK_Expense_WorkPublic_FindDetailHeader(ws, detailHeaderRow, detailCols)
            continue

        if !SSOK_Expense_WorkPublic_FindSummaryLayout(ws, detailHeaderRow, summaryInfo)
            continue

        if (summaryInfo.topRow <= detailHeaderRow + 1)
            continue

        return {ws:ws
            , detailHeaderRow:detailHeaderRow
            , dataStartRow:detailHeaderRow + 1
            , detailCols:detailCols
            , summaryTopRow:summaryInfo.topRow
            , priorCol:summaryInfo.priorCol
            , currentCol:summaryInfo.currentCol
            , categoryRows:summaryInfo.categoryRows
            , totalRow:summaryInfo.totalRow
            , categoryLabelCol:summaryInfo.labelCol}
    }

    errMsg := "서식에서 '집행내역' 표와 '유형별 사용현황' 표를 함께 찾지 못했습니다."
    errMsg .= "`n집행내역 표에는 날짜와 금액 열이 있어야 합니다."
    errMsg .= "`n유형별 사용현황에는 전월까지/당월 사용실적 열이 있어야 합니다."
    return ""
}

SSOK_Expense_WorkPublic_FindDetailHeader(ws, ByRef headerRow, ByRef cols)
{
    used := ws.UsedRange
    firstRow := used.Row
    firstCol := used.Column
    maxRows := used.Rows.Count
    maxCols := used.Columns.Count

    if (maxRows > 180)
        maxRows := 180
    if (maxCols > 60)
        maxCols := 60

    Loop, %maxRows%
    {
        r := firstRow + A_Index - 1
        temp := {date:0, time:0, content:0, target:0, amount:0, type:0, merchant:0}

        Loop, %maxCols%
        {
            c := firstCol + A_Index - 1
            key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            if (!temp.date && (InStr(key,"사용일자") || InStr(key,"집행일자")
                || InStr(key,"지출일자") || key = "일자"))
                temp.date := c
            else if (!temp.time && (InStr(key,"사용시간") || InStr(key,"집행시간") || key = "시간"))
                temp.time := c
            else if (!temp.content && (InStr(key,"집행내역") || InStr(key,"사용내역")
                || InStr(key,"집행내용") || InStr(key,"지출내용") || key = "내용"))
                temp.content := c
            else if (!temp.target && (InStr(key,"집행대상") || InStr(key,"사용대상") || key = "대상"))
                temp.target := c
            else if (!temp.amount && (InStr(key,"사용금액") || InStr(key,"집행금액")
                || InStr(key,"지출금액") || key = "금액"))
                temp.amount := c
            else if (!temp.type && (InStr(key,"집행유형") || key = "유형" || key = "구분"))
                temp.type := c
            else if (!temp.merchant && (InStr(key,"거래처") || InStr(key,"가맹점") || InStr(key,"업체")))
                temp.merchant := c
        }

        if (temp.date && temp.amount && (temp.content || temp.time || temp.target || temp.type))
        {
            headerRow := r
            cols := temp
            return true
        }
    }

    return false
}

SSOK_Expense_WorkPublic_FindSummaryLayout(ws, detailHeaderRow, ByRef info)
{
    used := ws.UsedRange
    firstCol := used.Column
    lastRow := used.Row + used.Rows.Count - 1
    lastCol := used.Column + used.Columns.Count - 1

    categoryRows := {}
    firstCatRow := 0
    lastCatRow := 0
    labelCol := 0
    totalRow := 0
    sectionRow := 0

    if (lastRow > detailHeaderRow + 250)
        lastRow := detailHeaderRow + 250
    if (lastCol > firstCol + 60)
        lastCol := firstCol + 60

    r := detailHeaderRow + 1
    while (r <= lastRow)
    {
        c := firstCol
        while (c <= lastCol)
        {
            txt := SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c))
            key := SSOK_Expense_WorkPublic_HeaderKey(txt)

            if (!sectionRow && InStr(key,"유형별사용현황"))
                sectionRow := r

            cat := SSOK_Expense_WorkPublic_TemplateCategory(txt)
            if (cat != "")
            {
                if !categoryRows.HasKey(cat)
                    categoryRows[cat] := r

                if (!firstCatRow || r < firstCatRow)
                    firstCatRow := r

                if (r > lastCatRow)
                    lastCatRow := r

                if (!labelCol)
                    labelCol := c
            }

            if (key = "합계" && firstCatRow && r >= firstCatRow)
            {
                if (!totalRow || r < totalRow)
                    totalRow := r
            }

            c++
        }

        r++
    }

    if (!firstCatRow)
        return false

    topRow := sectionRow ? sectionRow : firstCatRow - 3
    if (topRow <= detailHeaderRow)
        topRow := firstCatRow - 1

    priorCol := 0
    currentCol := 0

    scanStart := topRow
    if (scanStart < 1)
        scanStart := 1

    r := scanStart
    while (r <= firstCatRow)
    {
        c := firstCol
        while (c <= lastCol)
        {
            key := SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c)))

            if (!priorCol && InStr(key,"전월"))
                priorCol := c

            if (!currentCol && InStr(key,"당월"))
                currentCol := c

            c++
        }

        r++
    }

    if (!priorCol || !currentCol)
        return false

    if (!totalRow)
    {
        r := lastCatRow + 1
        limit := r + 5

        while (r <= lastRow && r <= limit)
        {
            c := firstCol
            while (c <= lastCol)
            {
                if (SSOK_Expense_WorkPublic_HeaderKey(SSOK_Expense_WorkPublic_CellText(ws.Cells(r,c))) = "합계")
                {
                    totalRow := r
                    if (!labelCol)
                        labelCol := c
                    break
                }
                c++
            }

            if (totalRow)
                break

            r++
        }
    }

    info := {topRow:topRow
        , priorCol:priorCol
        , currentCol:currentCol
        , categoryRows:categoryRows
        , totalRow:totalRow
        , labelCol:labelCol}

    return true
}

SSOK_Expense_WorkPublic_ClearDetailArea(ws, layout)
{
    startRow := layout.dataStartRow
    endRow := layout.summaryTopRow - 1

    if (endRow < startRow)
        return

    cols := layout.detailCols

    for _, col in [cols.date, cols.time, cols.content, cols.target, cols.amount, cols.type, cols.merchant]
    {
        if (!col)
            continue

        try ws.Range(ws.Cells(startRow,col), ws.Cells(endRow,col)).ClearContents()
    }
}

SSOK_Expense_WorkPublic_WriteDetail(ws, layout, rows)
{
    r := layout.dataStartRow
    cols := layout.detailCols

    for _, row in rows
    {
        displayContent := row.content

        if (displayContent = "")
            displayContent := row.merchant

        if (!cols.type)
            displayContent := "[" . SSOK_Expense_WorkPublic_CategoryDisplay(row.category) . "] " . displayContent

        ws.Cells(r, cols.date).Value2 := SSOK_Expense_WorkPublic_DateDisplay(row.date)

        if (cols.time)
            ws.Cells(r, cols.time).Value2 := ""

        if (cols.content)
            ws.Cells(r, cols.content).Value2 := displayContent

        if (cols.target)
            ws.Cells(r, cols.target).Value2 := ""

        ws.Cells(r, cols.amount).Value2 := row.amount

        if (cols.type)
            ws.Cells(r, cols.type).Value2 := SSOK_Expense_WorkPublic_CategoryDisplay(row.category)

        if (cols.merchant)
            ws.Cells(r, cols.merchant).Value2 := row.merchant

        r++
    }
}

SSOK_Expense_WorkPublic_WriteSummary(ws, layout, summary)
{
    priorTotal := 0
    currentTotal := 0

    for _, cat in ["회의비","경조사","위문","격려","물품구입등"]
    {
        item := summary[cat]
        priorTotal += item.prior
        currentTotal += item.current
    }

    for key, rowNo in layout.categoryRows
    {
        priorValue := 0
        currentValue := 0

        if (key = "위문격려")
        {
            priorValue := summary["위문"].prior + summary["격려"].prior
            currentValue := summary["위문"].current + summary["격려"].current
        }
        else if summary.HasKey(key)
        {
            priorValue := summary[key].prior
            currentValue := summary[key].current
        }
        else
            continue

        ws.Cells(rowNo, layout.priorCol).Value2 := priorValue
        ws.Cells(rowNo, layout.currentCol).Value2 := currentValue
    }

    if (layout.totalRow)
    {
        ws.Cells(layout.totalRow, layout.priorCol).Value2 := priorTotal
        ws.Cells(layout.totalRow, layout.currentCol).Value2 := currentTotal
    }
}

SSOK_Expense_WorkPublic_Classify(text)
{
    s := SSOK_Expense_WorkPublic_HeaderKey(text)

    if (s = "")
        return "물품구입등"

    if (InStr(s,"경조") || InStr(s,"조의") || InStr(s,"부의")
        || InStr(s,"축의") || InStr(s,"근조") || InStr(s,"조문")
        || InStr(s,"장례") || InStr(s,"결혼") || InStr(s,"화환"))
        return "경조사"

    if (InStr(s,"위문") || InStr(s,"위로") || InStr(s,"병문"))
        return "위문"

    if (InStr(s,"격려") || InStr(s,"포상") || InStr(s,"표창")
        || InStr(s,"사기진작") || InStr(s,"격려품"))
        return "격려"

    if (InStr(s,"회의") || InStr(s,"간담") || InStr(s,"협의")
        || InStr(s,"토론") || InStr(s,"설명회") || InStr(s,"오찬")
        || InStr(s,"만찬") || InStr(s,"다과") || InStr(s,"식사")
        || InStr(s,"식당") || InStr(s,"카페") || InStr(s,"음료"))
        return "회의비"

    if (InStr(s,"구입") || InStr(s,"구매") || InStr(s,"물품")
        || InStr(s,"소모품") || InStr(s,"기념품") || InStr(s,"선물")
        || InStr(s,"용품") || InStr(s,"제작") || InStr(s,"인쇄")
        || InStr(s,"화분"))
        return "물품구입등"

    return "물품구입등"
}

SSOK_Expense_WorkPublic_TemplateCategory(text)
{
    s := SSOK_Expense_WorkPublic_HeaderKey(text)

    if (s = "")
        return ""

    if (InStr(s,"위문") && InStr(s,"격려"))
        return "위문격려"

    if (InStr(s,"회의"))
        return "회의비"

    if (InStr(s,"경조"))
        return "경조사"

    if (InStr(s,"위문"))
        return "위문"

    if (InStr(s,"격려"))
        return "격려"

    if (InStr(s,"물품") || InStr(s,"구입") || InStr(s,"구매") || InStr(s,"기타"))
        return "물품구입등"

    return ""
}

SSOK_Expense_WorkPublic_CategoryDisplay(cat)
{
    if (cat = "회의비")
        return "회의비"
    if (cat = "경조사")
        return "경조사"
    if (cat = "위문")
        return "위문"
    if (cat = "격려")
        return "격려"
    if (cat = "위문격려")
        return "위문·격려"
    return "물품 구입 등"
}

SSOK_Expense_WorkPublic_SortRows(ByRef rows)
{
    n := rows.Length()

    if (n < 2)
        return

    Loop, % n - 1
    {
        i := A_Index
        minIndex := i

        Loop, % n - i
        {
            j := i + A_Index

            order1 := SSOK_Expense_WorkPublic_CategoryOrder(rows[j].category)
            order2 := SSOK_Expense_WorkPublic_CategoryOrder(rows[minIndex].category)

            if (order1 < order2)
                minIndex := j
            else if (order1 = order2 && rows[j].date < rows[minIndex].date)
                minIndex := j
        }

        if (minIndex != i)
        {
            temp := rows[i]
            rows[i] := rows[minIndex]
            rows[minIndex] := temp
        }
    }
}

SSOK_Expense_WorkPublic_CategoryOrder(cat)
{
    if (cat = "회의비")
        return 1
    if (cat = "경조사")
        return 2
    if (cat = "위문")
        return 3
    if (cat = "격려")
        return 4
    return 5
}

SSOK_Expense_WorkPublic_DateKey(value)
{
    s := Trim(value . "")

    if (s = "")
        return ""

    if RegExMatch(s, "^\d+(?:\.\d+)?$") && (s + 0) > 20000 && (s + 0) < 80000
    {
        days := Floor(s + 0)
        stamp := "18991230000000"
        EnvAdd, stamp, %days%, Days
        return SubStr(stamp, 1, 8)
    }

    digits := RegExReplace(s, "[^0-9]", "")

    if (StrLen(digits) >= 8)
        return SubStr(digits, 1, 8)

    return ""
}

SSOK_Expense_WorkPublic_DateDisplay(dateKey)
{
    if (dateKey = "")
        return ""

    if (StrLen(dateKey) < 8)
        return dateKey

    return SubStr(dateKey,1,4) . "-" . SubStr(dateKey,5,2) . "-" . SubStr(dateKey,7,2)
}

SSOK_Expense_WorkPublic_Amount(value)
{
    s := Trim(value . "")

    if (s = "")
        return ""

    s := StrReplace(s, ",", "")
    s := StrReplace(s, "원", "")
    s := RegExReplace(s, "[^0-9\.-]", "")

    if !RegExMatch(s, "^-?\d+(?:\.\d+)?$")
        return ""

    return Round(s + 0)
}

SSOK_Expense_WorkPublic_CellText(cell)
{
    try value := cell.Value2
    catch
        value := ""

    return Trim(value . "", " `t`r`n")
}

SSOK_Expense_WorkPublic_HeaderKey(s)
{
    s := s . ""
    s := StrReplace(s, "`r", "")
    s := StrReplace(s, "`n", "")
    s := StrReplace(s, Chr(160), "")
    s := StrReplace(s, "　", "")
    s := RegExReplace(s, "\s+", "")
    s := StrReplace(s, "·", "")
    s := StrReplace(s, "ㆍ", "")
    return s
}

SSOK_Expense_WorkPublic_FormatMoney(value)
{
    value := Round(value)
    s := value . ""
    sign := ""

    if (SubStr(s,1,1) = "-")
    {
        sign := "-"
        s := SubStr(s,2)
    }

    out := ""

    while (StrLen(s) > 3)
    {
        out := "," . SubStr(s, -2) . out
        s := SubStr(s, 1, StrLen(s) - 3)
    }

    return sign . s . out
}

SSOK_Expense_WorkPublic_HandleDrop(dropText, targetControl := "")
{
    global SSOK_WorkPublicPrevPath, SSOK_WorkPublicCurrentPath, SSOK_WorkPublicCardPath

    files := SSOK_Expense_DropExcelFiles(dropText)
    if (!IsObject(files) || !files.Length())
    {
        MsgBox, 48, 업무추진비공개, Excel 파일(.xlsx 또는 .xls)만 끌어 놓을 수 있습니다.
        return
    }

    if (targetControl = "SSOK_WorkPublicPrevDrop")
    {
        SSOK_WorkPublicPrevPath := files[1]
        GuiControl, SSOKWorkPublic:, SSOK_WorkPublicPrevDrop, % SSOK_WorkPublicPrevPath
    }
    else if (targetControl = "SSOK_WorkPublicCurrentDrop")
    {
        SSOK_WorkPublicCurrentPath := files[1]
        GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCurrentDrop, % SSOK_WorkPublicCurrentPath
    }
    else if (targetControl = "SSOK_WorkPublicCardDrop")
    {
        SSOK_WorkPublicCardPath := files[1]
        GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCardDrop, % SSOK_WorkPublicCardPath
    }
    else
    {
        ; 빈 곳에 여러 파일을 놓는 경우 빈 칸을 A -> B -> C 순서로 채웁니다.
        for _, path in files
        {
            if (SSOK_WorkPublicPrevPath = "")
            {
                SSOK_WorkPublicPrevPath := path
                GuiControl, SSOKWorkPublic:, SSOK_WorkPublicPrevDrop, %path%
            }
            else if (SSOK_WorkPublicCurrentPath = "")
            {
                SSOK_WorkPublicCurrentPath := path
                GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCurrentDrop, %path%
            }
            else if (SSOK_WorkPublicCardPath = "")
            {
                SSOK_WorkPublicCardPath := path
                GuiControl, SSOKWorkPublic:, SSOK_WorkPublicCardDrop, %path%
            }
        }
    }

    Gosub, SSOK_Expense_WorkPublic_UpdateStatus
}


SSOK_Expense_GetCopiedFilePath()
{
    format := 15  ; CF_HDROP

    Loop, 4
    {
        if DllCall("OpenClipboard", "Ptr", 0)
            break
        Sleep, 25
    }

    if !DllCall("IsClipboardFormatAvailable", "UInt", format)
    {
        try DllCall("CloseClipboard")
        return ""
    }

    hDrop := DllCall("GetClipboardData", "UInt", format, "Ptr")
    if (!hDrop)
    {
        DllCall("CloseClipboard")
        return ""
    }

    count := DllCall("shell32\DragQueryFileW", "Ptr", hDrop, "UInt", 0xFFFFFFFF, "Ptr", 0, "UInt", 0, "UInt")

    if (count < 1)
    {
        DllCall("CloseClipboard")
        return ""
    }

    ; 한 번에 여러 파일을 복사했으면 첫 번째 Excel 파일을 우선 사용
    selected := ""

    Loop, %count%
    {
        index := A_Index - 1
        len := DllCall("shell32\DragQueryFileW", "Ptr", hDrop, "UInt", index, "Ptr", 0, "UInt", 0, "UInt")
        VarSetCapacity(buf, (len + 1) * 2, 0)
        DllCall("shell32\DragQueryFileW", "Ptr", hDrop, "UInt", index, "Ptr", &buf, "UInt", len + 1, "UInt")
        path := StrGet(&buf, len, "UTF-16")

        if RegExMatch(path, "i)\.(xlsx|xls)$")
        {
            selected := path
            break
        }

        if (selected = "")
            selected := path
    }

    DllCall("CloseClipboard")

    if (selected != "" && !RegExMatch(selected, "i)\.(xlsx|xls)$"))
        return ""

    return selected
}

SSOK_Expense_BudgetDashboard_XlsxStyles()
{
    xml := "<styleSheet xmlns=""http://schemas.openxmlformats.org/spreadsheetml/2006/main""><fonts count=""3""><font><sz val=""11""/><name val=""맑은 고딕""/></font><font><b/><sz val=""11""/><name val=""맑은 고딕""/></font><font><b/><color rgb=""FFCC0000""/><sz val=""11""/><name val=""맑은 고딕""/></font></fonts><fills count=""4""><fill><patternFill patternType=""none""/></fill><fill><patternFill patternType=""gray125""/></fill><fill><patternFill patternType=""solid""><fgColor rgb=""FFFFDADA""/><bgColor indexed=""64""/></patternFill></fill><fill><patternFill patternType=""solid""><fgColor rgb=""FFFFFF99""/><bgColor indexed=""64""/></patternFill></fill></fills><borders count=""1""><border/></borders><cellStyleXfs count=""1""><xf/></cellStyleXfs><cellXfs count=""22""><xf xfId=""0""/><xf xfId=""0"" numFmtId=""3"" applyNumberFormat=""1""/><xf xfId=""0"" numFmtId=""10"" applyNumberFormat=""1""/><xf xfId=""0"" fontId=""1"" applyFont=""1""/>"
    Loop, 3
    {
        fill := A_Index = 1 ? 0 : A_Index
        Loop, 2
        {
            font := A_Index = 1 ? 0 : 2
            for _, format in [0, 3, 10]
                xml .= "<xf xfId=""0"" fontId=""" . font . """ fillId=""" . fill . """ numFmtId=""" . format . """ applyFont=""1"" applyFill=""1"" applyNumberFormat=""1""/>"
        }
    }
    return xml . "</cellXfs><cellStyles count=""1""><cellStyle name=""Normal"" xfId=""0"" builtinId=""0""/></cellStyles></styleSheet>"
}
SSOK_QuoteUnits(result, text) {
    units := "개|권|박스|세트|상자|묶음|봉지|봉|장|매|통|팩|대|조|식|건|자루|병|포|롤|쌍|벌|부|판|명|회|EA|BOX|SET"
    lines := StrSplit(StrReplace(text, "`r"), "`n")
    for _, row in result.rows {
        u := Trim(row.unit)
        if (u = "") {
            for _, line in lines {
                if (row.name = "" || !InStr(line, row.name))
                    continue
                if RegExMatch(line, "i)(?:^|[\s|])" . row.qty . "[ ]*(" . units . ")(?=[\s|]|$)", match) {
                    u := match1
                    break
                }
            }
        }
        if (u = "" && InStr(result.source, "도서"))
            u := "권"
        if (u = "" && RegExMatch(row.name, "i)(?:^|[\s\[(])(" . units . ")[\])]?$", match))
            u := match1
        row.unit := (u = "BOX" ? "박스" : u = "SET" ? "세트" : u = "EA" || u = "" ? "개" : u)
    }
}

SSOK_QuoteArm(mode) {
    global SSOK_QuotePreview, SSOK_QuotePending
    if (!SSOK_QuotePreview)
        return SSOK_Expense_Arm(mode)
    SSOK_QuotePending := mode
    Gui, SSOKExpense:Destroy
    ToolTip, 에듀파인 등록 창에서 Win+5를 다시 누르세요. (Esc 취소)
}

SSOKQuoteConfirm:
    SSOK_QuoteConfirmed := true
    Gui, QuoteBudget:Destroy
return

QuoteBudgetGuiEscape:
QuoteBudgetGuiClose:
#If SSOK_QuotePending && !SSOK_CardBusy && !SSOK_ExpenseBusy
Esc::
    Gui, QuoteBudget:Destroy
    SSOK_QuotePending := ""
    SSOK_ExpenseRows := []
    ToolTip
return
#If

SSOK_QuoteRun() {
    global SSOK_QuotePending, SSOK_ExpenseRows, SSOK_ExpenseBusy, SSOK_ExpenseReady
    global SSOK_CardBusy, SSOK_LegacyBusy, SSOK_ExpenseMode, SSOK_ExpenseCancel
    if (SSOK_CardBusy || SSOK_LegacyBusy || SSOK_ExpenseBusy || WinExist("간편 지출품의 - 견적서 확인"))
        return
    if SSOK_ExpenseReady {
        MsgBox, 48, SSOK, 기존 Win+1 작업을 먼저 마쳐 주세요.
        return
    }
    if !SSOK_QuotePending {
        SSOK_Expense_Capture(true)
        return
    }
    if !(WinActive("ahk_exe chrome.exe") || WinActive("ahk_exe msedge.exe")) {
        ToolTip, Chrome 또는 Edge 에듀파인 창에서 Win+5를 누르세요. (Esc 취소)
        return
    }
    target := WinExist("A")
    mode := SSOK_QuotePending
    if (mode = "all") {
        global SSOK_QuoteConfirmed
        SSOK_QuoteConfirmed := false
        SSOK_ExpenseBusy := true
        ToolTip
        try {
            Gui, QuoteBudget:New, +AlwaysOnTop +ToolWindow +HwndbudgetWindow, SSOK 품의등록
            Gui, QuoteBudget:Font, s10, Malgun Gothic
            Gui, QuoteBudget:Add, Text,, 품의등록에서 예산을 선택하고 품목내역 표를 표시하세요.
            Gui, QuoteBudget:Add, Button, w245 h36 gSSOKQuoteConfirm, 예산 선택 완료 - 자동 입력
            Gui, QuoteBudget:Add, Button, x+8 w80 h36 gQuoteBudgetGuiClose, 취소
            Gui, QuoteBudget:Show, x20 y60 NoActivate
            WinWaitClose, ahk_id %budgetWindow%
            if (!SSOK_QuoteConfirmed || SSOK_QuotePending != mode)
                return
            WinActivate, ahk_id %target%
            WinWaitActive, ahk_id %target%,, 2
            if ErrorLevel {
                MsgBox, 48, SSOK, 품의등록 창을 다시 활성화하고 Win+5를 누르세요.
                return
            }
            Sleep, 300
            if !WinActive("ahk_id " . target)
                return
        } finally {
            SSOK_ExpenseBusy := false
        }
    }
    data := mode
    for i, row in SSOK_ExpenseRows {
        fields := SSOK_Expense_RowFields(row, mode)
        fields[4] := row.unit != "" ? row.unit : "개"
        for j, v in fields
            data .= (j = 1 ? "`n" : "`t") . RegExReplace(v, "[\r\n\t]+", " ")
    }
    SSOK_QuotePending := ""
    SSOK_ExpenseCancel := false
    SSOK_ExpenseMode := mode
    overview := mode = "all" ? SSOK_Expense_WriteOverviewOnly(target, true) : ""
    if (mode = "all" && !overview) {
        MsgBox, 48, SSOK, 품의등록 창이 변경되어 입력을 중단했습니다.
        return
    }
    result := SSOK_CardRun(5, data, overview)
    if (result = "SSOK_SETUP")
        return
    if (SubStr(result, 1, 3) = "OK:") {
        result := SubStr(result, 4)
    } else
        result .= "`n입력된 행을 확인한 뒤 남은 품목만 다시 선택하세요."
    MsgBox, 64, SSOK Win+5, %result%
}

; SSOK_CARD_INLINE_BEGIN
; SSOK 에듀파인 확장 프로그램 단축키
#If SSOK_WinTwoContext()
#2::
    SSOK_WinTwoTap()
    KeyWait, 2
return
#If WinActive("ahk_exe msedge.exe") || WinActive("ahk_exe chrome.exe")
#3::
    KeyWait, LWin
    KeyWait, RWin
    KeyWait, 3
    SSOK_CardRun(7)
return
#4::
    KeyWait, LWin
    KeyWait, RWin
    KeyWait, 4
    if (WinActive("ahk_exe msedge.exe") || WinActive("ahk_exe chrome.exe"))
        SSOK_CardRun(8)
return
#9::
    KeyWait, 9
    SSOK_WinNineTap()
return
#If SSOK_CardBusy
Esc::
    SSOK_CardStop := true
return
#If

SSOK_WinTwoContext() {
    global SSOK_SixHwnd
    return WinActive("ahk_exe msedge.exe") || WinActive("ahk_exe chrome.exe")
        || (SSOK_SixHwnd && WinActive("ahk_id " . SSOK_SixHwnd))
        || WinActive("쏙 Win+2 ahk_class #32770 ahk_exe AutoHotkey.exe")
        || WinActive("SSOK Win+2 ahk_class #32770 ahk_exe AutoHotkey.exe")
}

SSOK_WinTwoTap() {
    global SSOK_TwoTaps, SSOK_TwoFirst, SSOK_TwoTarget, SSOK_TwoResetPending
    global SSOK_CardBusy, SSOK_CardMode, SSOK_CardStop
    current := WinExist("A")
    if (!SSOK_TwoTaps || A_TickCount - SSOK_TwoFirst > 1000 || current != SSOK_TwoTarget) {
        SSOK_TwoTaps := 0
        SSOK_TwoFirst := A_TickCount
        SSOK_TwoTarget := current
    }
    SSOK_TwoTaps += 1
    if (SSOK_TwoTaps >= 3) {
        SSOK_TwoResetPending := true
        if (SSOK_CardBusy && SSOK_CardMode = 6)
            SSOK_CardStop := true
        SetTimer, SSOK_WinTwoResetDispatch, -10
    } else {
        delay := Max(10, 1000 - (A_TickCount - SSOK_TwoFirst))
        SetTimer, SSOK_WinTwoDispatch, % -delay
    }
}

SSOK_WinTwoDispatch:
    if (GetKeyState("LWin", "P") || GetKeyState("RWin", "P") || GetKeyState("2", "P")) {
        SetTimer, SSOK_WinTwoDispatch, -40
        return
    }
    if (SSOK_TwoResetPending)
        return
    SSOK_TwoTaps := 0
    if (!WinActive("ahk_id " . SSOK_TwoTarget) || SSOK_CardBusy || SSOK_LegacyBusy || SSOK_ExpenseBusy)
        return
    if !(WinActive("ahk_exe msedge.exe") || WinActive("ahk_exe chrome.exe"))
        return
    SSOK_SixHwnd := 0
    Gui, SSOKResultSix:Destroy
    SSOK_CardRun(6)
return

SSOK_WinTwoResetDispatch:
    if (GetKeyState("LWin", "P") || GetKeyState("RWin", "P") || GetKeyState("2", "P")) {
        SetTimer, SSOK_WinTwoResetDispatch, -40
        return
    }
    if (SSOK_TwoResetPending) {
        if (SSOK_CardBusy && SSOK_CardMode = 6) {
            SSOK_CardStop := true
            SetTimer, SSOK_WinTwoResetDispatch, -120
            return
        }
        ; Another shortcut owns the shared connection: do not change its flags or hints.
        if (SSOK_CardBusy) {
            SSOK_TwoTaps := 0
            SSOK_TwoResetPending := false
            return
        }
        SSOK_SixHwnd := 0
        SSOK_SixMessage := ""
        Gui, SSOKResultSix:Destroy
        Gui, SSOKVendorHint:Destroy
        for _, title in ["쏙 Win+2", "SSOK Win+2"] {
            if WinActive(title . " ahk_class #32770 ahk_exe AutoHotkey.exe")
                WinClose
        }
        SSOK_TwoTaps := 0
        SSOK_TwoResetPending := false
        SSOK_CardStop := false
        ToolTip, Win+2 작업 초기화 완료 · 입력된 문서 값은 유지됩니다.
        SetTimer, SSOK_WinTwoClearResetHint, -1800
        return
    }
return

SSOK_WinTwoClearResetHint:
    if (!SSOK_CardBusy && !SSOK_ExpenseBusy && !SSOK_LegacyBusy)
        ToolTip
return

SSOK_WinNineTap() {
    global SSOK_NineTaps, SSOK_NineFirst, SSOK_NineTarget
    current := WinExist("A")
    if (!SSOK_NineTaps || A_TickCount - SSOK_NineFirst > 1000 || current != SSOK_NineTarget) {
        SSOK_NineTaps := 0
        SSOK_NineFirst := A_TickCount
        SSOK_NineTarget := current
    }
    SSOK_NineTaps += 1
    if (SSOK_NineTaps >= 3)
        SetTimer, SSOK_WinNineDispatch, -10
    else {
        delay := Max(10, 1000 - (A_TickCount - SSOK_NineFirst))
        SetTimer, SSOK_WinNineDispatch, % -delay
    }
}

SSOK_WinNineDispatch:
    if (GetKeyState("LWin", "P") || GetKeyState("RWin", "P") || GetKeyState("9", "P")) {
        SetTimer, SSOK_WinNineDispatch, -40
        return
    }
    if (!WinActive("ahk_id " . SSOK_NineTarget)) {
        SSOK_NineTaps := 0
        return
    }
    if (SSOK_CardBusy) {
        if (SSOK_NineTaps >= 3 && SSOK_CardMode = 9) {
            SSOK_CardStop := true
            SetTimer, SSOK_WinNineDispatch, -120
        } else
            SSOK_NineTaps := 0
        return
    }
    SSOK_NineReset := SSOK_NineTaps >= 3
    SSOK_NineTaps := 0
    SSOK_CardRun(9, "", "", SSOK_NineReset)
return

SSOK_CardRun(mode, quote := "", overview := "", resetPurchase := false, fromWinOne := false) {
    global SSOK_CardFromWinOne, SSOK_OneResetPending
    displayMode := fromWinOne ? 1 : (mode >= 6 && mode <= 8) ? mode - 4 : mode
    global SSOK_CardBusy, SSOK_CardStop, SSOK_ExpenseBusy, SSOK_LegacyBusy, SSOK_CardMode, SSOK_TwoResetPending
    if (SSOK_CardBusy || SSOK_ExpenseBusy || (SSOK_LegacyBusy && !(fromWinOne && mode = 5)))
        return
    SSOK_CardFromWinOne := fromWinOne
    SSOK_CardBusy := true
    SSOK_CardMode := mode
    SSOK_CardStop := false
    ssokTarget := WinExist("A")
    draftBefore := {}
    if (mode = 8) {
        WinGet, draftWindows, List, ahk_exe WXSClient.exe
        Loop, %draftWindows%
            draftBefore[draftWindows%A_Index%] := true
    }
    Random, suffix, 100000, 999999
    job := A_Temp "\ssok-card-" A_TickCount "-" suffix
    FileCreateDir, %job%
    try {
        if ErrorLevel
            throw Exception("작업 폴더 생성 실패")
        if (mode = 5) {
            FileAppend, %quote%, %job%\quote.tsv, UTF-8-RAW
            if ErrorLevel
                throw Exception("견적서 전달 실패")
            if (quote = "template") {
                ; Win+2 간편작성의 원본 함수를 호출해 날짜와 양식을 공유합니다.
                templates := SSOK_Expense_TemplateJson()
                FileAppend, %templates%, %job%\templates.json, UTF-8-RAW
                if ErrorLevel
                    throw Exception("간편작성 양식 전달 실패")
            }
        }
        if (overview != "") {
            FileAppend, %overview%, %job%\overview.txt, UTF-8-RAW
            if ErrorLevel
                throw Exception("개요 전달 실패")
        }
        ToolTip, SSOK Win+%displayMode% 연결 중 (Esc 중지)
        payload := SSOK_CardPayload()
        FileAppend, %payload%, %job%\run.ps1, UTF-8
        if ErrorLevel
            throw Exception("임시 실행 파일 작성 실패")
        browserMode := SSOK_GetBrowserMode()
        if (browserMode = "CDP") {
            cdpRunner := A_ScriptDir . "\extention\cdp-run.ps1"
            if !FileExist(cdpRunner)
                throw Exception("CDP 연결 파일이 없습니다. extention 폴더의 cdp-run.ps1을 확인하세요.")
            triggered := true
            Run, powershell.exe -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "%cdpRunner%" -Mode %mode% -JobDir "%job%",, Hide UseErrorLevel, pid
        } else {
            Run, powershell.exe -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "%job%\run.ps1" -Mode %mode% -JobDir "%job%",, Hide UseErrorLevel, pid
        }
        if ErrorLevel
            throw Exception("PowerShell 실행 실패")
        Loop {
            Sleep, 90
            if (SSOK_CardStop && !FileExist(job "\cancel"))
                FileAppend, stop, %job%\cancel
            if (!triggered && !SSOK_CardStop && FileExist(job "\ready")) {
                triggered := true
                if WinActive("ahk_id " . ssokTarget) {
                    triggerKey := resetPurchase ? 18 : mode + 8
                    SendInput, {LWin up}{RWin up}{Alt up}{Ctrl up}{Shift up}
                    Sleep, 120
                    SendInput, {F%triggerKey%}
                } else
                    SSOK_CardStop := true
            }
            if FileExist(job "\result") {
                FileRead, result, *P65001 %job%\result
                break
            }
            if FileExist(job "\status") {
                FileRead, status, *P65001 %job%\status
                if (mode = 6 && (InStr(status, "거래처를 직접") || InStr(status, "신규 등록 또는 추가 창"))) {
                    if (!vendorHint) {
                        ToolTip
                        Gui, SSOKVendorHint:New, +AlwaysOnTop -Caption +ToolWindow +E0x08000020
                        Gui, SSOKVendorHint:Color, FFE566
                        Gui, SSOKVendorHint:Margin, 24, 14
                        Gui, SSOKVendorHint:Font, s20 Bold c202020, Malgun Gothic
                        Gui, SSOKVendorHint:Add, Text, w460 Center BackgroundTrans, 거래처를 직접 입력하세요.
                        Gui, SSOKVendorHint:Show, AutoSize NoActivate y220 xCenter
                        vendorHint := true
                    }
                } else {
                    if (vendorHint) {
                        Gui, SSOKVendorHint:Destroy
                        vendorHint := false
                    }
                    ToolTip, SSOK Win+%displayMode% · %status%`nEsc 중지
                }
            }
            if (!formatted && FileExist(job "\input")) {
                FileRead, raw, *P65001 %job%\input
                cleaned := DOC_ProcessText(raw)
                if (cleaned = "")
                    throw Exception("개요 정리 실패")
                FileAppend, %cleaned%, %job%\formatted, UTF-8-RAW
                FileMove, %job%\formatted, %job%\output
                formatted := true
            }
            Process, Exist, %pid%
            if (!ErrorLevel && !FileExist(job "\result"))
                throw Exception("연결 도구가 종료되었습니다. PowerShell 실행 정책이나 보안 프로그램에 의해 차단된 경우 학교 전산 담당자에게 확인하세요.")
        }
    } catch err {
        result := err.Message
    } finally {
        ToolTip
        Gui, SSOKVendorHint:Destroy
        SSOK_CardFromWinOne := false
        SSOK_CardBusy := false
        SSOK_CardMode := 0
        SSOK_CardCleanup(job)
    }
    if (mode = 6 && SSOK_TwoResetPending)
        return
    if (mode = 9 && (result = "SSOK_SHOP_OK" || result = "SSOK_SHOP_RESET" || SSOK_CardStop))
        return
    if (mode = 9 && result = "SSOK_SETUP") {
        MsgBox, 48, 쏙 Win+9, 원인행위 화면에서 Win+9를 누르고 쇼핑몰을 선택하세요.`n같은 브라우저의 장바구니에서 다시 Win+9를 누르세요.`n응답이 없으면 에듀파인 연결 관리에서 확장 프로그램을 다시 로드하세요.
        return
    }
    if (fromWinOne && SSOK_OneResetPending)
        return result
    if (result = "SSOK_SETUP") {
        MsgBox, 48, 쏙 Win+%displayMode%, 에듀파인 탭에서 연결을 확인하세요.`n설치 및 재연결은 쏙의 [업무용 도구] → [에듀파인 연결 관리]에서 할 수 있습니다.
        return result
    }
    if (mode = 8 && result = "SSOK_PREPARE_DRAFT") {
        SSOK_WaitReceiptDraft(draftBefore)
        return
    }
    if (mode = 5)
        return result
    if (mode = 6) {
        if (InStr(result, "SSOK_PAUSED") || InStr(result, "사용자가 중지했습니다."))
            return
        if RegExMatch(result, "^\s*(?:\[Edge/Chrome [0-9.]+\]\s*)?승낙사항 저장 완료\.")
            return
        SSOK_ShowSixResult(result)
        return
    }
    if (mode = 7 && RegExMatch(result, "^\s*(?:\[Edge/Chrome [0-9.]+\]\s*)?SSOK_CARD_IMPORTED\s*$"))
        return
    if (mode = 7 && InStr(result, "개요에서 총금액·소요예산 등 금액 항목 한 곳을 확인해 주세요."))
        result := "[중단]  개요에 금액이 입력되지 않았습니다. 확인해 주세요."
    if (mode = 7 && InStr(result, "기존 법인카드 사용내역이 있어 중복으로 가져오지 않았습니다."))
        result := "[중단]  기존 법인카드 사용내역이 있어 중복으로 가져오지 않았습니다. 내역을 다시 확인하세요."
    MsgBox, 64, SSOK Win+%displayMode%, %result%
}

SSOK_ShowSixResult(result) {
    global SSOK_SixMessage, SSOK_SixHwnd
    if RegExMatch(result, "^\s*1\s*$") {
        Gui, SSOKResultSix:Destroy
        SSOK_SixHwnd := 0
        SSOK_SixMessage := ""
        return
    }
    SSOK_SixMessage := "SSOK Win+2 [" . A_Hour . ":" . A_Min . ":" . A_Sec . "] " . result
    Gui, SSOKResultSix:Destroy
    Gui, SSOKResultSix:New, +AlwaysOnTop +ToolWindow +LabelSSOKSix +HwndSSOK_SixHwnd, SSOK Win+2
    Gui, SSOKResultSix:Font, s10, Malgun Gothic
    Gui, SSOKResultSix:Add, Text, w480 +0x80, %SSOK_SixMessage%
    Gui, SSOKResultSix:Add, Button, w100 h32 gSSOKSixClose Default, 확인
    Gui, SSOKResultSix:Add, Button, x+10 w140 h32 gSSOKSixCopy, 결과 복사 (Ctrl+C)
    Gui, SSOKResultSix:Show, AutoSize NoActivate
}

#If SSOK_SixHwnd && WinActive("ahk_id " . SSOK_SixHwnd)
^c::
SSOKSixCopy:
    Clipboard := SSOK_SixMessage
return
#If

SSOKSixClose:
SSOKSixEscape:
    SSOK_SixHwnd := 0
    Gui, SSOKResultSix:Destroy
return

SSOK_CardPayload() {
    data := ""
    part =
(
param([ValidateSet(5,6,7,8,9)][int]$Mode,[string]$JobDir)
$ErrorActionPreference='Stop'
$utf=[Text.UTF8Encoding]::new($false)
function Publish([string]$name,[string]$value){
    $path=Join-Path $JobDir $name
    for($attempt=0;$attempt -lt 12;$attempt++){
        try{
            [IO.File]::WriteAllText("$path.tmp",$value,$utf)
            Move-Item -LiteralPath "$path.tmp" -Destination $path -Force
            return
        }catch{
            if($attempt -eq 11){throw}
            Start-Sleep -Milliseconds 40
        }
    }
}
function Invoke-Extension {
    $server=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,49357)
    $server.ExclusiveAddressUse=$true
    $server.Start()
    try{
        $token=[guid]::NewGuid().ToString('N')
        $job=@{mode=$Mode;token=$token}
        if($Mode -eq 5){
            $lines=[IO.File]::ReadAllLines("$JobDir\quote.tsv",$utf)
            if($lines.Length -eq 1 -and $lines[0] -eq 'template'){
                $job.quote=@{kind='template';templates=@([IO.File]::ReadAllText("$JobDir\templates.json",$utf)|ConvertFrom-Json)}
            }else{
                if($lines.Length -lt 2 -or $lines[0] -notin 'all','items','cause'){throw '품목 자료 오류'}
                $overview=if($lines[0] -eq 'all'){[IO.File]::ReadAllText("$JobDir\overview.txt",$utf)}else{''}
                $job.quote=@{kind=$lines[0];overview=$overview;rows=@($lines[1..($lines.Length-1)])}
            }
        }
        $until=(Get-Date).AddMinutes(22)
        $limit=(Get-Date).AddSeconds(8)
        Publish 'ready' '1'
        while((Get-Date) -lt $until){
            if(Test-Path "$JobDir\cancel"){return '사용자가 중지했습니다.'}
            if((Get-Date) -gt $limit){
                if($connected){return '확장 연결이 끊겼습니다. 입력 내역을 확인하세요.'}
                return 'SSOK_SETUP'
            }
            if(!$server.Pending()){Start-Sleep -Milliseconds 35;continue}
            $client=$server.AcceptTcpClient()
            try{
                $stream=$client.GetStream()
                $stream.ReadTimeout=1500
                $stream.WriteTimeout=1500
                $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::GetEncoding(28591),$false,4096,$true)
                if($reader.ReadLine() -cne 'POST /ssok HTTP/1.1'){continue}
                $origin='';$size=0;$hostHeader=''
                while($line=$reader.ReadLine()){
                    if($line -match '^Origin: (.+)$'){$origin=$Matches[1]}
                    if($line -match '^Host: (.+)$'){$hostHeader=$Matches[1]}
                    if($line -match '^Content-Length: (\d+)$'){$size=[int]$Matches[1]}
                }
                if($origin -cne 'chrome-extension://igmpfaclohebphcfifkmcalhnehaniim' -or $hostHeader -ne '127.0.0.1:49357' -or $size -lt 1 -or $size -gt 1048576){continue}
                $chars=[char[]]::new($size)
                if($reader.ReadBlock($chars,0,$size) -ne $size){continue}
                $msg=$utf.GetString([Text.Encoding]::GetEncoding(28591).GetBytes($chars))|ConvertFrom-Json
                $reply=@{}
                if(!$connected){
                    if($msg.mode -ne $Mode){continue}
                    $connected=$true
                    $reply=$job
                }else{
                    if($msg.token -cne $token){continue}
                    if($msg.status -and $msg.status -ne $last){Publish 'status' $msg.status;$last=$msg.status}
                    if($msg.input -and !$sent){Publish 'input' $msg.input;$sent=$true}
                    if($sent -and (Test-Path "$JobDir\output")){
                        $reply.output=[IO.File]::ReadAllText("$JobDir\output",$utf)
                        $sent=$false
                    }
                    if($msg.done){$reply.stop=$true}
                }
                $limit=(Get-Date).AddSeconds(10)
                $bytes=$utf.GetBytes(($reply|ConvertTo-Json -Depth 6 -Compress))
                $nl=[Environment]::NewLine
                $header=$utf.GetBytes("HTTP/1.1 200 OK${nl}Content-Type: application/json${nl}Cache-Control: no-store${nl}Connection: close${nl}Content-Length: $($bytes.Length)$nl$nl")
                $stream.Write($header,0,$header.Length)
                $stream.Write($bytes,0,$bytes.Length)
                if($reply.stop){return $msg.done}
            }finally{$client.Dispose()}
        }
        return '작업 시간이 초과되었습니다.'
    }finally{$server.Stop()}
}
)
    data .= part "`n"
    part =
(
try {
    $answer=Invoke-Extension
} catch {
    $answer='중단 · '+$_.Exception.Message
} finally {
    Publish 'result' $answer
}
)
    data .= part "`n"
    return data
}
; SSOK_CARD_INLINE_END

#If WinActive("ahk_exe WXSClient.exe")
#4::
    KeyWait, LWin
    KeyWait, RWin
    KeyWait, 4
    SSOK_DraftEight()
return
#If

SSOK_WaitReceiptDraft(before)
{
    global SSOK_CardBusy, SSOK_CardStop, SSOK_CardMode
    SSOK_CardBusy := true
    SSOK_CardMode := 8
    started := A_TickCount
    target := 0
    infoLastClick := 0
    try {
        Loop {
            if (SSOK_CardStop)
                throw Exception("사용자가 중지했습니다.")
            if (A_TickCount - started > 180000)
                throw Exception("새 기안 창 대기 시간이 초과되었습니다. 기안 창에서 Win+4로 진행하세요.")
            ToolTip, SSOK Win+4 · 새 기안 창과 결재정보 대기 중 (최대 3분)`nEsc 중지
            if (!target) {
                candidates := []
                WinGet, windows, List, ahk_exe WXSClient.exe
                Loop, %windows% {
                    hwnd := windows%A_Index%
                    WinGetTitle, title, ahk_id %hwnd%
                    if (!before.HasKey(hwnd) && InStr(title, "기안"))
                        candidates.Push(hwnd)
                }
                if (candidates.Length() > 1)
                    throw Exception("새 기안 창이 여러 개입니다. 작업할 창에서 직접 Win+4를 누르세요.")
                if (candidates.Length() = 1) {
                    target := candidates[1]
                    WinActivate, ahk_id %target%
                }
            }
            if (target) {
                if !WinExist("ahk_id " . target)
                    throw Exception("새 기안 창이 닫혔습니다.")
                if WinActive("ahk_id " . target) {
                    hits := SSOK_DraftEightNodes(target)
                    ready := true
                    for _, key in ["part","6호","7호","line","submit"]
                        if (hits[key].Length() != 1)
                            ready := false
                    if (ready) {
                        ToolTip
                        SSOK_DraftEight(false)
                        return
                    }
                    if (!infoLastClick || A_TickCount - infoLastClick >= 2000) {
                        tabs := []
                        root := SSOK_Expense_MSAA_FromWindow(target, -4)
                        SSOK_ReceiptInfoTab(root, 0, tabs)
                        if (tabs.Length() = 1) {
                            tabs[1].accDoDefaultAction(0)
                            infoLastClick := A_TickCount
                        }
                    }
                }
            }
            Sleep, 400
        }
    } catch e {
        MsgBox, 48, 쏙 Win+4, % "[중단]  " . e.Message
    } finally {
        ToolTip
        SSOK_CardBusy := false
        SSOK_CardMode := 0
    }
}

SSOK_ReceiptInfoTab(acc, depth, tabs)
{
    if (depth > 28 || !IsObject(acc))
        return
    state := SSOK_Expense_MSAA_Get(acc,"State",0)
    role := SSOK_Expense_MSAA_Get(acc,"Role",0)
    name := SSOK_Expense_MSAA_Get(acc,"Name",0)
    if (!(state & 0x18001) && (role = 30 || role = 37 || role = 43) && RegExMatch(name,"^결재정보(?:\s|[0-9]|$)"))
        tabs.Push(acc)
    for _, c in SSOK_Expense_MSAA_GetChildren(acc)
        if (c.kind = 2)
            SSOK_ReceiptInfoTab(c.acc, depth+1, tabs)
}

SSOK_DraftEightFind(acc, depth, hits)
{
    if (hits.part.Length() && hits["6호"].Length() && hits["7호"].Length() && hits.line.Length() && hits.submit.Length())
        return
    if (depth > 28 || !IsObject(acc))
        return
    role := SSOK_Expense_MSAA_Get(acc, "Role", 0)
    name := SSOK_Expense_MSAA_Get(acc, "Name", 0)
    state := SSOK_Expense_MSAA_Get(acc, "State", 0)
    if !(state & 0x8000) {
        if (role = 45 && name = "부분공개")
            hits.part.Push({acc:acc, child:0})
        if (role = 44 && (name = "6호" || name = "7호"))
            hits[name].Push({acc:acc, child:0})
        if (role = 46 && name = "나의결재선")
            hits.line.Push({acc:acc, child:0})
        if ((role = 30 || role = 43) && Trim(name) = "결재올림" && !(state & 0x18001))
            hits.submit.Push({acc:acc, child:0})
    }
    for _, c in SSOK_Expense_MSAA_GetChildren(acc)
        if (c.kind = 2)
            SSOK_DraftEightFind(c.acc, depth+1, hits)
}
SSOK_DraftEightNodes(target)
{
    hits := {part:[], "6호":[], "7호":[], line:[], submit:[]}
    root := SSOK_Expense_MSAA_FromWindow(target, -4)
    SSOK_DraftEightFind(root, 0, hits)
    return hits
}
SSOK_DraftEight(prepareOnly := false)
{
    static busy := false
    if (busy)
        return
    busy := true
    target := WinExist("A")
    try {
        hits := SSOK_DraftEightNodes(target)
        for _, key in ["part","6호","7호","line","submit"]
            if (hits[key].Length() != 1)
                throw Exception("기안 화면에서 부분공개·공개제한근거·나의결재선을 확인하세요.")
        if !WinActive("ahk_id " . target)
            throw Exception("기안 창이 변경되었습니다.")
        p := hits.part[1]
        if !(SSOK_Expense_MSAA_Get(p.acc,"State",0) & 0x10)
            p.acc.accDoDefaultAction(0)
        Sleep, 180
        for _, key in ["6호","7호"] {
            c := hits[key][1]
            wanted := (key = "7호")
            checked := !!(SSOK_Expense_MSAA_Get(c.acc,"State",0) & 0x10)
            if (checked != wanted)
                c.acc.accDoDefaultAction(0)
        }
        c := hits.line[1]
        c.acc.accSelect(1,0)
        Sleep, 100
        if !WinActive("ahk_id " . target)
            throw Exception("기안 창을 확인하세요.")
        SendInput, {Home}
        Sleep, 80
        value := SSOK_Expense_MSAA_Get(c.acc,"Value",0)
        if (value = "" || InStr(value,"현재 결재선") || InStr(value,"선택"))
            SendInput, {Down}
        ; 선택 변경 이벤트가 결재경로를 적용할 때까지 기다립니다.
        Sleep, 2500
        value := SSOK_Expense_MSAA_Get(c.acc,"Value",0)
        if (value = "" || InStr(value,"현재 결재선") || InStr(value,"선택"))
            throw Exception("첫 번째 나의 결재선을 확인하세요.")
        p := hits.part[1], six := hits["6호"][1], seven := hits["7호"][1]
        if (!(SSOK_Expense_MSAA_Get(p.acc,"State",0) & 0x10) || (SSOK_Expense_MSAA_Get(six.acc,"State",0) & 0x10) || !(SSOK_Expense_MSAA_Get(seven.acc,"State",0) & 0x10))
            throw Exception("부분공개·6호 해제·7호 선택을 확인하세요.")
        activeWindow := WinExist("A")
        sameWindow := (activeWindow = target || DllCall("GetAncestor","Ptr",activeWindow,"UInt",3,"Ptr") = DllCall("GetAncestor","Ptr",target,"UInt",3,"Ptr"))
        ready := sameWindow && (hits.submit.Length() = 1) && DllCall("IsWindowEnabled","Ptr",target)
        if (!ready)
            throw Exception("결재올림 버튼을 확인하세요. 검색 결과 " . hits.submit.Length() . "개")
        p := hits.part[1], six := hits["6호"][1], seven := hits["7호"][1]
        if (!(SSOK_Expense_MSAA_Get(p.acc,"State",0) & 0x10) || (SSOK_Expense_MSAA_Get(six.acc,"State",0) & 0x10) || !(SSOK_Expense_MSAA_Get(seven.acc,"State",0) & 0x10))
            throw Exception("공개 설정이 변경되어 결재올림을 중단했습니다.")
        if (prepareOnly)
            return
        hits.submit[1].acc.accDoDefaultAction(0)
        SSOK_ConfirmInternalDraft(target)
    } catch e {
        msg := "[중단]  " . e.Message
        MsgBox, 48, 쏙 Win+4, %msg%
    } finally {
        busy := false
    }
}

SSOK_InternalDraftPrompt(text) {
    text := RegExReplace(text, "\s", "")
    return text = "수신자를지정하지않으면내부결재로처리됩니다.계속하시겠습니까?"
}

SSOK_InternalDraftDialogNodes(acc, child, depth, hits) {
    if (depth > 24 || !IsObject(acc))
        return
    role := SSOK_Expense_MSAA_Get(acc,"Role",child)
    state := SSOK_Expense_MSAA_Get(acc,"State",child)
    name := Trim(SSOK_Expense_MSAA_Get(acc,"Name",child))
    if (!(state & 0x18001)) {
        if (role = 41 && name != "")
            hits.messages.Push(name)
        if (role = 43 && name = "확인")
            hits.ok.Push({acc:acc,child:child})
    }
    if (child)
        return
    for _, c in SSOK_Expense_MSAA_GetChildren(acc) {
        if (c.kind = 2)
            SSOK_InternalDraftDialogNodes(c.acc,0,depth+1,hits)
        else if (c.kind = 1)
            SSOK_InternalDraftDialogNodes(acc,c.id,depth+1,hits)
    }
}

SSOK_ConfirmInternalDraft(target) {
    global SSOK_CardBusy, SSOK_CardMode, SSOK_CardStop
    WinGet, targetPid, PID, ahk_id %target%
    started := A_TickCount
    Loop {
        if (SSOK_CardBusy && SSOK_CardMode = 8 && SSOK_CardStop)
            return
        if (A_TickCount - started > 10000)
            return
        popup := WinExist("A")
        if (popup && popup != target) {
            WinGet, popupPid, PID, ahk_id %popup%
            owner := DllCall("GetAncestor","Ptr",popup,"UInt",3,"Ptr")
            targetOwner := DllCall("GetAncestor","Ptr",target,"UInt",3,"Ptr")
            if (popupPid != targetPid || owner != targetOwner)
                return
            hits := {messages:[],ok:[]}
            root := SSOK_Expense_MSAA_FromWindow(popup,-4)
            SSOK_InternalDraftDialogNodes(root,0,0,hits)
            if (hits.messages.Length() = 1 && hits.ok.Length() = 1 && SSOK_InternalDraftPrompt(hits.messages[1])) {
                if WinActive("ahk_id " . popup)
                    hits.ok[1].acc.accDoDefaultAction(hits.ok[1].child)
                return
            }
            ; Never acknowledge a different warning or a second confirmation.
            if (hits.messages.Length())
                return
        }
        Sleep, 150
    }
}

SSOK_Expense_WriteBrowser(target) {
    global SSOK_ExpenseRows, SSOK_ExpenseMode, SSOK_ExpenseReady, SSOK_ExpenseStage, SSOK_ExpenseCancel
    mode := SSOK_ExpenseMode
    if (mode != "all" && mode != "items" && mode != "cause")
        mode := "all"
    data := mode
    for _, row in SSOK_ExpenseRows {
        fields := SSOK_Expense_RowFields(row, mode)
        fields[4] := row.unit != "" ? row.unit : "개"
        for j, value in fields
            data .= (j = 1 ? "`n" : "`t") . RegExReplace(value,"[\r\n\t]+"," ")
    }
    overview := mode = "all" ? SSOK_Expense_WriteOverviewOnly(target,true) : ""
    if (mode = "all" && !overview)
        return false
    SSOK_ExpenseCancel := false
    SSOK_ExpenseStage := "browser-input"
    SSOK_ExpenseReady := false
    SSOK_Expense_HideRegisterProgress()
    global SSOK_OneResetPending
    result := SSOK_CardRun(5,data,overview,false,true)
    if (SSOK_OneResetPending)
        return false
    if (SubStr(result,1,3) = "OK:") {
        SSOK_ExpenseStage := ""
        MsgBox, 64, 간편 지출품의 Win+1, % SubStr(result,4)
        return true
    }
    ; Re-arm only failures known to occur before any row was entered.
    if (result = "SSOK_SETUP" || InStr(result,"CDP 전용 브라우저") || InStr(result,"선택한 유형에 맞는 품목내역 표")) {
        SSOK_ExpenseReady := true
        SSOK_ExpenseStage := "auto"
    } else {
        SSOK_ExpenseStage := ""
        result .= "`n입력된 행을 확인한 뒤 남은 품목만 새로 읽어 주세요."
    }
    if (result != "SSOK_SETUP")
        MsgBox, 48, 간편 지출품의 Win+1, %result%
    return false
}

SSOK_CardCleanup(job) {
    ; Cleanup must never replace a completed result or the original error.
    prefix := A_Temp . "\ssok-card-"
    if (SubStr(job,1,StrLen(prefix)) != prefix || InStr(SubStr(job,StrLen(prefix)+1),"\") || InStr(job,".."))
        return false
    pending := 0
    for _, file in ["run.ps1","ready","overview.txt","quote.tsv","templates.json","input","output","formatted","cancel","status","result"] {
        for _, suffix in ["", ".tmp"] {
            path := job . "\" . file . suffix
            try {
                if FileExist(path) {
                    FileDelete, %path%
                    if ErrorLevel
                        pending++
                }
            } catch cleanupError {
                pending++
            }
        }
    }
    try {
        if FileExist(job) {
            FileRemoveDir, %job%
            if ErrorLevel
                pending++
        }
    } catch cleanupError {
        pending++
    }
    if (pending) {
        try SSOK_Expense_Log("card-cleanup-pending count=" . pending)
    }
    return pending = 0
}
