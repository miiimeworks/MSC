#NoTrayIcon
#Region ;**** Directives created by AutoIt3Wrapper_GUI ****
#AutoIt3Wrapper_Icon=App.ico
#AutoIt3Wrapper_Outfile=..\MIIIMESnapshotCreator.exe
#AutoIt3Wrapper_UseX64=n
#AutoIt3Wrapper_Res_Description=MIIIME Snapshot Creator
#AutoIt3Wrapper_Res_Fileversion=1.0.0.1
#AutoIt3Wrapper_Res_ProductName=MIIIME Snapshot Creator
#AutoIt3Wrapper_Res_ProductVersion=1.0.0.1
#AutoIt3Wrapper_Res_LegalCopyright=MIIIME
#EndRegion ;**** Directives created by AutoIt3Wrapper_GUI ****

; =================================================================================================
; MIIIME Snapshot Creator (MSC)
;   동영상을 창에 드롭하면 INI 설정대로 ffmpeg.exe (App\ffmpeg\ffmpeg.exe) 를 실행해 균등 분할 스냅샷 시트(JPG / PNG)를 만듭니다.
;   기반: MIIIME Tools 템플릿 (MIIIMETools.au3). 코드 규칙: MIIIMEGuide_Coding.md
;   도구 고유 코드: [2] 설정 항목 표 / [3] ffmpeg 명령 조립 / [4] 작업 대기열 / [9] 화면
; =================================================================================================

#include <File.au3>
#include <FileConstants.au3>
#include <AutoItConstants.au3>
#include <StringConstants.au3>
#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include <WinAPIShPath.au3>   ; _GetAbsPath 의 _WinAPI_PathCanonicalize 용
; >>>>> [OPTIONAL: GUI] BEGIN  (GUI 가 없는 도구는 BEGIN ~ END 전체 삭제) >>>>>
#include <ButtonConstants.au3>
#include <EditConstants.au3>
#include <StaticConstants.au3>
#include <GuiEdit.au3>
#include <SendMessage.au3>
#include <WinAPIGdi.au3>
; <<<<< [OPTIONAL: GUI] END <<<<<

Opt('MustDeclareVars', 1)

; =================================================================================================
; [Constants] 버전 / 타이틀
;   $APP_VERSION 은 #AutoIt3Wrapper_Res_Fileversion / Res_ProductVersion / INI 헤더 / Change.Log 와 항상 같은 값이어야 합니다.
; =================================================================================================
Global Const $APP_VERSION = "1.0.0.1"
Global Const $APP_TITLE = "MIIIME Snapshot Creator"    ; 메시지 창 제목 / 로그 세션 헤더에 사용

; =================================================================================================
; [Constants] 에러 코드  (MHL 과 동일한 체계. 사용하지 않는 코드는 그대로 두어도 됩니다)
;   1000번대 = 일반 / 시작 오류,  2000번대 = 파일 / 레지스트리 작업 오류,  3000번대 = 크래시 관련
;   도구에서 새 코드가 필요하면 번호가 겹치지 않게 이 블록에 이어서 추가하고 MIIIMEGuide_Coding.md 의 표도 갱신합니다.
; =================================================================================================
Global Const $ERR_SUCCESS = 0
Global Const $ERR_GENERAL = 1000
Global Const $ERR_LAUNCH_FAILED = 1001
Global Const $ERR_ALREADY_RUNNING = 1002
Global Const $ERR_PERMISSION = 1003       ; 관리자 권한 필요
Global Const $ERR_REG_SHARED_BUSY = 1004  ; (MHL 전용 — 다른 런처가 같은 레지스트리 키 사용 중)
Global Const $ERR_JUNCTION_CREATE = 2001
Global Const $ERR_JUNCTION_DELETE = 2002
Global Const $ERR_FILE_COPY = 2003
Global Const $ERR_FILE_DELETE = 2004
Global Const $ERR_BACKUP_RESTORE = 2005
Global Const $ERR_REG_WRITE = 2006
Global Const $ERR_CRASH_DETECTED = 3001
Global Const $ERR_CRASH_RECOVERED = 3002

; =================================================================================================
; [Constants] 고정 문자열
; =================================================================================================
Global Const $INI_EXT = ".ini"           ; 설정 파일 확장자 (실행 파일명 + .ini)
Global Const $LOG_EXT = ".log"           ; 로그 파일 확장자 (실행 파일명 + .log)
Global Const $LOG_OLD_SUFFIX = ".old"    ; 로테이션된 이전 로그 접미사 (예: MIIIMEName.log.old)
Global Const $INI_MISSING_SENTINEL = Chr(1)  ; IniRead 기본값 — 존재 불가 문자 (키 없음 판별용)
Global Const $EXIT_SUCCESS = 0           ; 정상 종료 ExitCode

; --- 미메툴즈 식별자 규격 (MTM / MLS 가 이 규칙으로 미메 프로그램을 식별합니다) ---
;   미메런처 프로세스 : 실행파일명에 _M 접미사        독립실행 미메툴즈 : 실행파일명에 MIIIME 접두사
;   호스트 흔적       : 폴더 / 파일명에 _bakk 접미사   임시 폴더         : %TEMP%\MIIIME_ 접두사
; ※ 새 도구의 실행파일명은 반드시 "MIIIME" 로 시작해야 MTM 이 알아봅니다.
;   $MIIIME_TOOL_PREFIX 를 제외한 아래 상수는 코드에서 직접 참조하지 않는 문서화 목적입니다. (MHL 과 동일한 방식)
Global Const $MIIIME_TOOL_PREFIX = "MIIIME"         ; [0] 에서 실행파일명 접두사 확인에 사용
Global Const $MIIIME_BAKK_MARKER = "_bakk"          ; (문서화 전용)
Global Const $MIIIME_TEMP_PREFIX = "MIIIME_"        ; (문서화 전용)

; =================================================================================================
; [Constants] INI 섹션명  (MIIIME Snapshot Creator_Guide.ini 의 섹션 순서와 같게 유지)
;   [General] [Layout] 은 설정 창의 쪽 이름과 같습니다. (원본 프로그램 기준. 미메툴즈 기본형과 다름)
; =================================================================================================
Global Const $INI_SEC_OPTIONS = "Options"
Global Const $INI_SEC_GENERAL = "General"
Global Const $INI_SEC_LAYOUT = "Layout"
Global Const $INI_SEC_ADVANCED = "Advanced"
Global Const $INI_HEADER_1 = "; MIIIME Snapshot Creator Configuration"   ; 새로 만드는 INI 맨 위 주석 (MIIIME Snapshot Creator_Guide.ini 와 같게)
Global Const $INI_HEADER_2 = "; ⓒ 2026 MIIIME"
Global Const $INI_HEADER_VER = "; Version "               ; 뒤에 $APP_VERSION 을 붙임
Global Const $RAWDAT_DIR_REL = "\App\RawDat"              ; 실행 폴더에 INI 가 없을 때 먼저 찾아보는 폴더

; =================================================================================================
; [Constants] ffmpeg 실행  (ffmpeg 명령줄은 _FFmpeg_BuildCmd 한 곳에서만 조립)
; =================================================================================================
Global Const $FFMPEG_DIR_REL = "\App\ffmpeg"                    ; 실행 폴더 기준 ffmpeg 폴더 (ffmpeg 실행 시 작업 폴더로도 사용)
Global Const $FFMPEG_EXE_REL = $FFMPEG_DIR_REL & "\ffmpeg.exe"   ; 실행 폴더 기준 ffmpeg.exe 위치
Global Const $FMT_JPG = "jpg"              ; General OutputFormat 값
Global Const $FMT_PNG = "png"
Global Const $FMT_ALL = "all"
Global Const $SNAP_BG_COLOR = "000000"     ; 시트 배경색 기본값 (RRGGBB). INI 값이 비었을 때의 대체값. 타일 사이 간격은 0 으로 고정
Global Const $SNAP_DUR_DEFAULT = 5.0       ; 영상 길이를 읽지 못했을 때 사용할 길이 (초)
Global Const $SNAP_DUR_MIN = 0.1           ; 이보다 짧게 읽히면 읽기 실패로 봄 (초)
Global Const $SNAP_TILE_MIN_W = 16         ; 타일 한 칸의 최소 너비 (픽셀)
Global Const $SNAP_MID_OFFSET = 0.5        ; FirstFrame=0 일 때 첫 장의 위치 = 한 칸 구간(길이 / 칸 수)의 가운데
Global Const $SNAP_TIME_DECIMALS = 3       ; ffmpeg -ss 시각의 소수 자릿수
Global Const $SNAP_SEEK_MAX_SHOTS = 36     ; 빠른 방식(칸마다 해당 시각으로 이동)을 쓰는 최대 칸 수 (Columns x Rows). 넘으면 느린 방식(전체 디코딩).
;                                            칸마다 영상 입력을 따로 열어 디코더가 칸 수만큼 생기므로 메모리와 명령줄 길이를 고려해 보수적으로 제한. (Guide.ini 에도 같은 값을 적어 둘 것)
Global Const $SNAP_SEEK_LEN = 2            ; 빠른 방식에서 칸마다 읽는 길이 (초). 이 구간의 첫 프레임 1장만 사용하고 나머지는 읽지 않음
Global Const $MODE_SEEK = "seek"           ; 처리 방식: 빠른 방식 (칸마다 시각으로 이동)
Global Const $MODE_FPS = "fps"             ; 처리 방식: 느린 방식 (fps 필터로 전체 디코딩)
Global Const $DRAGQUERY_COUNT = 0xFFFFFFFF ; DragQueryFileW 에 이 인덱스를 주면 드롭된 파일 개수를 돌려줌
Global Const $QUOTE = '"'                  ; 경로 / 텍스트를 감싸는 따옴표
Global Const $CMD_FILE_SEP = "|"           ; 파일 목록 구분자 (Windows 파일명에 쓸 수 없는 문자)
Global Const $FLD_SEP = "|"                ; 설정 항목 표 / 쪽 제목의 구분자
Global Const $RES_OK = 1                   ; 파일 처리 결과
Global Const $RES_SKIP = 2
Global Const $RES_FAIL = 3
Global Const $LOG_OUT_MAX = 2000           ; 로그에 남기는 ffmpeg 출력의 최대 글자 수
Global Const $SUMMARY_FAIL_MAX = 3         ; 완료 메시지에 이름을 보여주는 실패 파일 최대 개수
Global Const $POLL_SLEEP_MS = 10           ; 메인 루프 간격 (ms)
Global Const $FILE_DIALOG_TITLE = "Select movie files"
Global Const $MOVIE_EXTS = "|avi|mkv|mp4|wmv|mov|mpg|mpeg|flv|webm|ts|m2ts|mts|rmvb|m4v|3gp|ogv|vob|divx|asf|f4v|"   ; 동영상으로 처리하는 확장자 (드롭 / 명령줄 파일 거르기. 앞뒤 | 필수)
Global Const $FILE_DIALOG_FILTER = "Movie files (*.avi;*.mkv;*.mp4;*.wmv;*.mov;*.mpg;*.mpeg;*.flv;*.webm;*.ts;*.m2ts;*.mts;*.rmvb;*.m4v;*.3gp;*.ogv;*.vob;*.divx;*.asf;*.f4v)|All files (*.*)"   ; 위 $MOVIE_EXTS 와 같은 목록

; =================================================================================================
; [Constants] 타임스탬프  ([Layout] TimeStamp = 글꼴파일|크기|색상|정렬|효과)
; =================================================================================================
Global Const $STAMP_FONT_DIR = "\Fonts\"    ; @WindowsDir 기준 글꼴 폴더
Global Const $STAMP_SIZE_DEF = 28           ; 글자 크기 (완성된 시트의 픽셀 기준)
Global Const $STAMP_SIZE_MIN = 8
Global Const $STAMP_SIZE_MAX = 500
Global Const $STAMP_COLOR_DEF = "FFFFFF"
Global Const $STAMP_ALIGN_LEFT = "l"
Global Const $STAMP_ALIGN_CENTER = "c"
Global Const $STAMP_ALIGN_RIGHT = "r"
Global Const $STAMP_FX_SHADOW = "s"
Global Const $STAMP_FX_OUTLINE = "o"
Global Const $STAMP_MARGIN = 10             ; 칸 가장자리에서의 여백 (픽셀)
Global Const $STAMP_SHADOW_PX = 2           ; 그림자 거리 (픽셀)
Global Const $STAMP_OUTLINE_PX = 2          ; 테두리 두께 (픽셀)
Global Const $STAMP_FX_COLOR = "black"      ; 그림자 / 테두리 색
Global Const $RE_STAMP_FONT = "^[^\\/:'""\[\];,=]+\.(?i)(ttf|otf|ttc)$"   ; 글꼴은 파일 이름만 (필터 문법 문자 금지)
Global Const $STAMP_FIELDS = 5              ; 항목 개수
Global Const $STAMP_F_FONT = 0
Global Const $STAMP_F_SIZE = 1
Global Const $STAMP_F_COLOR = 2
Global Const $STAMP_F_ALIGN = 3
Global Const $STAMP_F_FX = 4

; =================================================================================================
; [Constants] 입력 검사용 정규식
; =================================================================================================
Global Const $RE_INT = "^-?\d+$"
Global Const $RE_FLOAT = "^\d+(\.\d+)?$"
Global Const $RE_COLOR = "^[0-9A-Fa-f]{6}$"
Global Const $RE_COLOR_PREFIX = "(?i)^(#|0x)"   ; 색 입력 앞의 # 또는 0x 제거용
Global Const $RE_TRAIL_SLASH = "\\+$"           ; 경로 끝의 \ (따옴표 이스케이프 방지)
Global Const $RE_FILENAME = "^.*\\"             ; 경로에서 폴더 부분 제거 → 파일명만
Global Const $RE_FILEEXT = "^.*\."              ; 경로에서 마지막 . 앞부분 제거 → 확장자만 (. 이 없으면 경로 전체가 남아 목록과 맞지 않음)

; =================================================================================================
; [Constants] 설정 항목 표  (INI 읽기 / 기본 INI 생성 / 설정 창이 모두 이 표 하나를 사용합니다)
;   형식: 섹션|키|종류|기본값|최소|최대|설정 창 표시 이름|설정 창 쪽
;   종류: int / float (최소~최대 검사), text (최대는 글자 수), color (RRGGBB), bool (0 / 1)
;   기본값이 비어 있으면 "사용 안 함 / 비어 있음" 이라는 뜻입니다.
;   쪽 = 섹션: 1 = General, 2 = Layout   ※ 새 항목은 여기 한 줄 + _Fields 목록 + _FFmpeg_BuildCmd 에 추가
;   ctx 키 이름은 "섹션_키" 입니다. (예: Layout_Columns)
; =================================================================================================
Global Const $FLD_SAVEPATH = "General|SavePath|text||0|260|Save folder|1"
Global Const $FLD_FORMAT = "General|OutputFormat|text|jpg|1|16|Format (jpg/png/all)|1"
Global Const $FLD_SUFFIX = "General|OutputSuffix|text||0|64|Output suffix|1"
Global Const $FLD_JPGQ = "General|JpgQuality|int|90|1|100|JPG quality|1"
Global Const $FLD_PNGC = "General|PngCompression|int|6|0|9|PNG compression (0-9)|1"
Global Const $FLD_OVERWRITE = "General|Overwrite|bool|1|0|1|Overwrite existing|1"
Global Const $FLD_SHOWMSG = "General|ShowMessage|bool|1|0|1|Show result message|1"
Global Const $FLD_COLUMNS = "Layout|Columns|int|4|1|20|Columns|2"
Global Const $FLD_ROWS = "Layout|Rows|int|1|1|100|Rows|2"
Global Const $FLD_WIDTH = "Layout|Width|int|3000|64|10000|Sheet width|2"
Global Const $FLD_FIRSTFRAME = "Layout|FirstFrame|bool|0|0|1|Start at first frame|2"
Global Const $FLD_BGCOLOR = "Layout|BgColor|color||||Background (RRGGBB)|2"
Global Const $FLD_TIMESTAMP = "Layout|TimeStamp|stamp||0|100|Timestamp|2"   ; 값 안의 | 는 표 구분자와 무관 (INI 값)
; 표의 열 번호
Global Const $F_SEC = 0
Global Const $F_KEY = 1
Global Const $F_TYPE = 2
Global Const $F_DEF = 3
Global Const $F_MIN = 4
Global Const $F_MAX = 5
Global Const $F_LABEL = 6
Global Const $F_PAGE = 7
Global Const $F_COLS = 8                   ; 열 개수
Global Const $FT_INT = "int"
Global Const $FT_FLOAT = "float"
Global Const $FT_TEXT = "text"
Global Const $FT_COLOR = "color"
Global Const $FT_BOOL = "bool"
Global Const $FT_STAMP = "stamp"

; =================================================================================================
; [Constants] 로그
;   LogLevel 은 "남길 메시지의 최소 단계" 입니다. (MHL 0~4 표준. 자세한 내용: MIIIMEGuide_LogStandard.md)
;     0 = 끄기,  1 = DEBUG 이상 (전체),  2 = INFO 이상,  3 = WARN 이상,  4 = ERROR 만
; =================================================================================================
Global Const $LOG_LEVEL_OFF = 0
Global Const $LOG_LEVEL_DEBUG = 1
Global Const $LOG_LEVEL_INFO = 2
Global Const $LOG_LEVEL_WARN = 3
Global Const $LOG_LEVEL_ERROR = 4
Global Const $LOG_LEVEL_MAX = 4              ; LogLevel 최대값 (범위 체크용)
Global Const $LOG_DEFAULT_LEVEL = 0          ; INI 가 없거나 값이 범위 밖일 때의 기본값 (끄기)
Global Const $LOG_ROTATE_DEFAULT = 5242880   ; 로그 최대 크기 기본값 (5 MB). 넘으면 .log.old 로 교체
Global Const $LOG_RETRY_MAX = 5              ; _Log: 파일 열기 최대 재시도 횟수
Global Const $LOG_RETRY_DELAY_MS = 50        ; _Log: 재시도 간격 (ms)

; =================================================================================================
; [Constants] 기본값 / 이름  (INI 가 없거나 값이 잘못되었을 때 사용)
; =================================================================================================
Global Const $DEF_RETRY_LIMIT = 10          ; _RobustDelete / _RobustMove 최대 재시도 횟수
Global Const $DEF_RETRY_DELAY_MS = 50       ; 재시도 간격 (ms)
Global Const $DEF_SEEK_MIN_DUR = 120        ; 영상 길이(초)가 이 값보다 짧으면 빠른 방식(seek) 대신 느린 방식(fps) 사용. 짧은 영상은 전체 디코딩이 더 빠름. 0 = 항상 빠른 방식
Global Const $GUID_TRIM_LEN = 1               ; _GenerateUUID: GUID 양쪽의 중괄호 { } 제거 길이
Global Const $UUID_RAND_MIN = 1000          ; _GenerateUUID 대체 ID 의 난수 범위 (Scriptlet.TypeLib 사용 불가 시)
Global Const $UUID_RAND_MAX = 9999


; =================================================================================================
; [Constants] Win32 API 값
;   ※ $DWMWA_WINDOW_CORNER_PREFERENCE 는 include 에 따라 정의 여부가 달라질 수 있어 $MY_ 접두사의 자체 상수를 씁니다.
; =================================================================================================
Global Const $MY_DWMWA_CORNER = 33          ; DWMWA_WINDOW_CORNER_PREFERENCE (Win11 모서리 설정)
Global Const $DWMWCP_DONOTROUND = 1         ; DWM_WINDOW_CORNER_PREFERENCE: 둥글게 하지 않음
Global Const $SIZEOF_DWORD = 4              ; sizeof(DWORD) — DwmSetWindowAttribute 의 cbAttribute 인수
Global Const $PROC_QUERY_LIMITED = 0x1000   ; PROCESS_QUERY_LIMITED_INFORMATION (_GetProcessPath 용)
Global Const $PATH_BUF_LEN = 1024           ; 프로세스 경로 버퍼 (문자 수)
; MessageBox 아이콘 ($MB_ICONERROR=16 / $MB_ICONWARNING=48 / $MB_ICONINFORMATION=64) 과
; Yes/No 반환값 ($IDYES=6 / $IDNO=7) 은 <WindowsConstants.au3> 에 정의되어 있어 재선언하지 않습니다.

; =================================================================================================
; [Constants] 다크 테마 색상  (MIIIME Dark Square Theme — 자세한 내용: MIIIMEGuide_DarkSquareTheme.md)
; =================================================================================================
Global Const $THEME_BG = 0x212121       ; 창 / 컨트롤 배경 (다크 그레이)
Global Const $THEME_TEXT = 0xE0E0E0     ; 기본 텍스트 (밝은 회색)
Global Const $THEME_STATUS = 0x888888   ; 상태 표시 텍스트 (흐림)
Global Const $THEME_ACCENT = 0x90CAF9   ; 포인트 색 (밝은 파랑)
Global Const $THEME_ERROR = 0xFF5252    ; 오류 텍스트 (빨강)
Global Const $THEME_WARN = 0xFFD740     ; 경고 텍스트 (노랑)

; =================================================================================================
; [Constants] 메시지 창 크기  (_MsgBoxSquare / _MsgBoxYesNo)
; =================================================================================================
Global Const $MSGBOX_W = 400
Global Const $MSGBOX_H = 170
; 내부 레이아웃 (MSGBOX_W / H 기준 상대 좌표)
Global Const $MSGBOX_MARGIN = 20                              ; 레이블 좌측 / 상단 여백
Global Const $MSGBOX_LBL_W = $MSGBOX_W - $MSGBOX_MARGIN * 2   ; 레이블 너비
Global Const $MSGBOX_LBL_H = 90                               ; 레이블 높이
Global Const $MSGBOX_BTN_Y = 125                              ; 버튼 상단 Y 좌표
Global Const $MSGBOX_BTN_W = 80                               ; OK 버튼 너비
Global Const $MSGBOX_BTN_H = 28                               ; 버튼 높이
Global Const $MSGBOX_YESNO_GAP = 6                            ; Yes / No 버튼 사이 간격
Global Const $MSGBOX_YESNO_BTNW = 80                          ; Yes / No 버튼 너비

; >>>>> [OPTIONAL: GUI] BEGIN  (GUI 가 없는 도구는 BEGIN ~ END 전체 삭제) >>>>>
; =================================================================================================
; [Constants] GUI 크기 / 레이아웃  (창 크기를 조절하지 않으므로 모든 좌표를 정수 상수로 직접 지정. 각각 독립적으로 조정 가능)
; =================================================================================================
; --- 메인 창 ---
Global Const $WIN_W = 330
Global Const $WIN_H = 212
Global Const $DROP_X = 10                 ; 드롭 영역
Global Const $DROP_Y = 10
Global Const $DROP_W = 310
Global Const $DROP_H = 120
Global Const $BTN_Y = 142                 ; 버튼 줄 Y 좌표
Global Const $BTN_H = 28
Global Const $BTN_ADD_X = 10              ; Add Files 버튼
Global Const $BTN_ADD_W = 154
Global Const $BTN_SET_X = 166             ; Settings 버튼
Global Const $BTN_SET_W = 154
Global Const $STATUS_X = 10               ; 상태 줄
Global Const $STATUS_Y = 184
Global Const $STATUS_W = 310
Global Const $STATUS_H = 18
Global Const $DROP_BG = 0x2B2B2B          ; 드롭 영역 배경 (창 배경보다 약간 밝게)
; --- 설정 창 ---
Global Const $SET_W = 460
Global Const $SET_H = 334
Global Const $SET_PAGE_COUNT = 2          ; 쪽 개수 (General / Layout)
Global Const $SET_PAGE_TITLES = "General|Layout"
Global Const $SET_PAGE_BTN_Y = 10         ; 쪽 버튼
Global Const $SET_PAGE_BTN_W = 100
Global Const $SET_PAGE_BTN_H = 26
Global Const $SET_PAGE_BTN_X1 = 20
Global Const $SET_PAGE_BTN_X2 = 122
Global Const $SET_ROW_Y0 = 52             ; 첫 행 Y 좌표
Global Const $SET_ROW_PITCH = 30          ; 행 간격
Global Const $SET_LBL_X = 20              ; 이름 Label
Global Const $SET_LBL_W = 165
Global Const $SET_LBL_H = 17
Global Const $SET_LBL_DY = 5              ; Label 의 Y 보정 (입력창과 세로 위치 맞춤)
Global Const $SET_CTL_X = 190             ; 입력창 / 체크박스
Global Const $SET_CTL_W = 250
Global Const $SET_CTL_H = 25
Global Const $SET_CHK_W = 20
Global Const $SET_CHK_H = 20
Global Const $SET_CHK_DY = 3
Global Const $SET_HINT_Y = 272
Global Const $SET_HINT_W = 420
Global Const $SET_HINT_H = 17
Global Const $SET_HINT = "Format: jpg, png or all.   Empty suffix = same name as the movie."
Global Const $SET_HINT_LAYOUT = "Timestamp: font.ttf|size|color|l/c/r|s/o   Empty = off."
Global Const $SET_BTN_Y = 294
Global Const $SET_BTN_W = 90
Global Const $SET_BTN_H = 28
Global Const $SET_BTN_RESET_X = 20
Global Const $SET_BTN_OK_X = 258
Global Const $SET_BTN_CANCEL_X = 350
Global Const $INPUT_PAD_LEFT = 5          ; _SetInputPadding: 입력창 좌 / 우 여백
Global Const $INPUT_PAD_TOP = 4           ; _SetInputPadding: 위쪽 여백 권장값 (수직 위치 조정)
; --- 버튼 눌린 표시 해제 (_Btn_Release) ---
Global Const $MY_BM_SETSTYLE = 0xF4       ; 버튼 스타일 변경 메시지
Global Const $MY_BS_PUSHBUTTON = 0        ; 일반 버튼 스타일
Global Const $MY_BTN_REDRAW = 1           ; BM_SETSTYLE 의 lParam: 다시 그리기
; <<<<< [OPTIONAL: GUI] END <<<<<

; =================================================================================================
; [Globals] 전역 상태 컨텍스트
;   이 도구의 전역 상태는 $g_oCtx (Scripting.Dictionary) 하나뿐입니다. 새 전역 변수를 만들지 말고 $g_oCtx.Item("키") 를 쓰세요.
;   키 목록과 설정 위치는 MIIIMEGuide_Coding.md 의 "$g_oCtx 키" 표에 적습니다.
;   ※ 이 객체가 만들어지기 전에는 _Log 를 호출할 수 없습니다. 생성 실패 시 메시지 창을 띄우고 종료합니다.
;     (_MsgBoxSquare 는 아래쪽 [8-2] 에 정의되어 있지만 AutoIt 은 함수 정의 위치와 상관없이 호출할 수 있습니다.)
; =================================================================================================
Global $g_oCtx = ObjCreate("Scripting.Dictionary")
If Not IsObj($g_oCtx) Then
	_MsgBoxSquare($MB_ICONERROR, $APP_TITLE, "Failed to create context object (Scripting.Dictionary).")
	Exit
EndIf

; =================================================================================================
; [0] 메인 흐름 시작
;   순서가 중요합니다. (각 단계의 이유는 주석 참조)
;   도구 고유 코드는 이 흐름에 직접 쓰지 말고 [9] 의 _Main_Tool 안에 작성하세요.
; =================================================================================================

; [Step 1] 초기화
;   _Init_Context : 기본값 / 세션 ID / 경로 (이 시점에는 INI 를 아직 읽지 않음 → _Log 는 기본 LogLevel 로 동작)
;   _Load_Config  : INI 읽기. INI 가 없어도 기본값으로 계속 진행합니다.
;   _Parse_Args   : 명령줄 인수. --debug 는 여기서 즉시 LogLevel 에 반영되므로 이후 모든 로그에 적용됩니다.
_Init_Context()
_Load_Config()
_Parse_Args()

; [Step 2] 로그 세션 시작
;   세션 헤더를 먼저 기록해야 이후 단계의 로그가 헤더 다음에 남습니다.
_Log("CORE", "========== [Session Started] " & $APP_TITLE & " v" & $APP_VERSION & " ID: " & $g_oCtx.Item("SessionID") & " ==========", "INFO")
_Log("CORE", "[Init] Config: " & $g_oCtx.Item("IniFile") & ($g_oCtx.Item("IniFound") ? "" : " (not found - using defaults)"), "INFO")
If $g_oCtx.Item("RawDat") = "copied" Then _Log("CORE", "[Init] Config copied from RawDat.", "INFO")
If $g_oCtx.Item("RawDat") = "failed" Then _Log("CORE", "[Init] Failed to copy config from RawDat. Code: " & $ERR_FILE_COPY, "WARN")



; [Step 5] 종료 핸들러 등록
;   ※ 이후 어느 시점에서 Exit 이 발생해도 _Safe_Exit_Routine 이 실행됩니다.
;   점검 단계(Step 3~4)의 Exit 에서는 정리할 것이 없으므로 그 뒤에 등록합니다.
OnAutoItExitRegister("_Safe_Exit_Routine")

; [Step 6] 도구 본체 실행  ([9] 사용자 정의 구역)
_Main_Tool()

; [Step 7] 종료 (OnAutoItExitRegister 에 의해 _Safe_Exit_Routine 자동 호출)
Exit

; =================================================================================================
; [1-1] 시작·종료 / 초기화 함수  ([Options] [Advanced] [Tool])
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _Init_Context
; 기본값, 세션 ID, 기본 경로, INI / 로그 파일명을 설정합니다. (INI 는 읽지 않음 — _Load_Config 가 담당)
;   이 함수가 끝나면 _Log 를 안전하게 호출할 수 있습니다. (LogLevel 기본값 = 끄기)
; -------------------------------------------------------------------------------------------------
Func _Init_Context()
	; 로그 / 재시도 기본값 (INI 가 없거나 값이 잘못되었을 때 그대로 사용됨)
	$g_oCtx.Item("LogLevel") = $LOG_DEFAULT_LEVEL
	$g_oCtx.Item("Adv_LogRotateSize") = $LOG_ROTATE_DEFAULT
	$g_oCtx.Item("Adv_RetryLimit") = $DEF_RETRY_LIMIT
	$g_oCtx.Item("Adv_RetryDelay") = $DEF_RETRY_DELAY_MS
	$g_oCtx.Item("Adv_SeekMinDuration") = $DEF_SEEK_MIN_DUR
	_Fields_SetDefaults()   ; [2] 설정 항목 기본값
	_Queue_Init()           ; [4] 작업 대기열 상태

	$g_oCtx.Item("ToolName") = $APP_TITLE
	$g_oCtx.Item("SessionID") = _GenerateUUID()

	; 기본 경로: 실행 파일 기준
	;   예) MIIIMEName.exe → MIIIMEName.ini / MIIIMEName.log (같은 폴더)
	$g_oCtx.Item("DirBase") = @ScriptDir
	Local $sBaseName = StringRegExpReplace(@ScriptFullPath, "\.[^.]*$", "")
	$g_oCtx.Item("IniFile") = $sBaseName & $INI_EXT
	$g_oCtx.Item("LogFile") = $sBaseName & $LOG_EXT
	$g_oCtx.Item("IniFound") = FileExists($g_oCtx.Item("IniFile"))


EndFunc   ;==>_Init_Context

; -------------------------------------------------------------------------------------------------
; Function: _Load_Config
; INI 파일에서 설정을 읽어 $g_oCtx 에 저장합니다. INI 가 없으면 기본값을 유지하고 조용히 돌아갑니다.
;   읽는 순서 = MIIIMETools_Guide.ini 의 섹션 순서 ([Options] → [General] → [Layout] → [Advanced]).
;   새 설정을 추가할 때: ① 이 함수에 읽기 추가 ② Guide.ini 에 설명 추가 ③ 필요하면 상수 추가
;   주의: 읽은 값은 반드시 범위를 검사하고, 잘못되면 기본값으로 되돌립니다.
; -------------------------------------------------------------------------------------------------
Func _Load_Config()
	; INI 가 없으면 App\RawDat 의 INI 를 복사하고, 그것도 없으면 기본값으로 새로 만듦 (실패해도 기본값으로 계속 진행)
	; 로그는 아직 시작 전이므로 결과만 ctx "RawDat" 에 남기고 [Step 2] 에서 기록
	$g_oCtx.Item("RawDat") = ""
	If Not $g_oCtx.Item("IniFound") Then
		Local $sRawIni = $g_oCtx.Item("DirBase") & $RAWDAT_DIR_REL & "\" & StringRegExpReplace($g_oCtx.Item("IniFile"), $RE_FILENAME, "")
		If Not FileExists($sRawIni) Then
			_Create_DefaultIni()
		ElseIf FileCopy($sRawIni, $g_oCtx.Item("IniFile")) Then
			FileSetAttrib($g_oCtx.Item("IniFile"), "-R")   ; 원본이 읽기 전용이어도 설정 저장이 되도록
			$g_oCtx.Item("RawDat") = "copied"
		Else
			$g_oCtx.Item("RawDat") = "failed"
		EndIf
		$g_oCtx.Item("IniFound") = FileExists($g_oCtx.Item("IniFile"))
	EndIf
	If Not $g_oCtx.Item("IniFound") Then Return
	Local $sIni = $g_oCtx.Item("IniFile")

	; --- [Options] ---
	Local $iLogLevel = Number(IniRead($sIni, $INI_SEC_OPTIONS, "LogLevel", $LOG_DEFAULT_LEVEL))
	If $iLogLevel >= $LOG_LEVEL_OFF And $iLogLevel <= $LOG_LEVEL_MAX Then $g_oCtx.Item("LogLevel") = $iLogLevel   ; 유효 범위 0~4

	; --- [General] [Layout] --- (설정 항목 표 기반. 표 순서 = INI 순서)
	_Load_Settings()

	; --- [Advanced] ---
	Local $iRotate = Number(IniRead($sIni, $INI_SEC_ADVANCED, "LogRotationSize", $LOG_ROTATE_DEFAULT))
	If $iRotate > 0 Then $g_oCtx.Item("Adv_LogRotateSize") = $iRotate
	Local $iRetryLimit = Number(IniRead($sIni, $INI_SEC_ADVANCED, "RetryLimit", $DEF_RETRY_LIMIT))
	If $iRetryLimit > 0 Then $g_oCtx.Item("Adv_RetryLimit") = $iRetryLimit
	Local $iRetryDelay = Number(IniRead($sIni, $INI_SEC_ADVANCED, "RetryDelay", $DEF_RETRY_DELAY_MS))
	If $iRetryDelay >= 0 Then $g_oCtx.Item("Adv_RetryDelay") = $iRetryDelay
	Local $iSeekMin = Number(IniRead($sIni, $INI_SEC_ADVANCED, "SeekMinDuration", $DEF_SEEK_MIN_DUR))
	If $iSeekMin >= 0 Then $g_oCtx.Item("Adv_SeekMinDuration") = $iSeekMin
EndFunc   ;==>_Load_Config

; -------------------------------------------------------------------------------------------------
; Function: _Parse_Args
; 명령줄 인수 처리. _Load_Config 직후에 호출하므로 --debug 는 이후 모든 로그에 적용됩니다.
;   --debug : LogLevel 을 DEBUG(전체 기록) 로 강제 (INI 의 LogLevel 보다 우선)
;   도구 고유 인수는 Switch 안에 Case 를 추가하세요. (대소문자 구분 없음)
; -------------------------------------------------------------------------------------------------
Func _Parse_Args()
	Local $i
	For $i = 1 To $CmdLine[0]
		Switch StringLower($CmdLine[$i])
			Case "--debug"
				$g_oCtx.Item("LogLevel") = $LOG_LEVEL_DEBUG
			Case Else
				; 옵션이 아닌 인수 = 동영상 파일 경로 (exe 에 파일을 드롭했거나 명령줄로 넘긴 경우)
				$g_oCtx.Item("CmdFiles") = $g_oCtx.Item("CmdFiles") & $CmdLine[$i] & $CMD_FILE_SEP
		EndSwitch
	Next
EndFunc   ;==>_Parse_Args



; =================================================================================================
; [1-4] 시작·종료 / 종료 루틴 (OnAutoItExitRegister)
;   [0] 의 Step 5 에서 등록됩니다. 등록 이후에는 어떤 이유로 Exit 이 되든(정상 종료 / 오류 / 사용자 종료) 이 함수가 실행됩니다.
;   - 정리 순서는 "시작할 때 한 일의 반대 순서" 로 합니다.
;   - 창을 띄우거나 오래 기다리지 마세요. (종료 중입니다)
;   - 도구가 만든 임시 파일 / 잠금 / 등록 정보가 있으면 여기서 되돌립니다. 도구 고유 정리는 [9] 의 _Custom_Unregister 에 작성.
; =================================================================================================
Func _Safe_Exit_Routine()
	_Log("CORE", "[Exit] Cleanup Routine Started...", "INFO")

	_Custom_Unregister()   ; 사용자 정의 정리 ([9])

	_Log("CORE", "========== [Session Terminated] ==========", "INFO")
EndFunc   ;==>_Safe_Exit_Routine

; =================================================================================================
; [8-1] 공용 기반 / 유틸리티 함수
;   여러 구역에서 공통으로 쓰는 함수입니다. 도구 고유 함수는 [9] 에 작성하세요.
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _Log
; 로그 기록 + 로테이션 (크기 초과 시 .old 로 백업)
;   형식: [YYYY/MM/DD HH:MM:SS] [LEVEL] [MODULE] Message
;   $sSender : 모듈 코드 (대문자). 공통 코드: CORE(시작 / 종료 / 초기화) / FS / REG / PROC / ASSETS / ... 도구 고유 코드는 도구 약자 (예: MTM, MLS, MSC)
;   $sMsg    : 로그 메시지 (영어. 예: "[Init] Config loaded")
;   $sLevel  : "DEBUG" / "INFO" / "WARN" / "ERROR"  (그 밖의 값은 INFO 로 처리)
;   LogLevel 은 "남길 최소 단계"입니다. 메시지 가중치(DEBUG=1 INFO=2 WARN=3 ERROR=4)가 LogLevel 이상이면 기록합니다.
;     LogLevel=0 끄기 / 1 전체 / 2 INFO 이상 / 3 WARN 이상 / 4 ERROR 만  (자세한 내용: MIIIMEGuide_LogStandard.md)
;   - 로그 파일은 실행 파일명 + .log (실행 폴더, ANSI). 크기가 Adv_LogRotateSize 를 넘으면 .log.old 로 교체. (읽기 전용 파일은 교체하지 않음)
;   - 파일이 잠겨 있으면 짧게 재시도하고, 계속 실패하면 DEBUG 모드(LogLevel=1)에서만 콘솔로 대신 출력합니다.
;   - $g_oCtx 가 만들어진 뒤(_Init_Context 이후)에만 호출할 수 있습니다.
; -------------------------------------------------------------------------------------------------
Func _Log($sSender, $sMsg, $sLevel = "INFO")
	Local $iLogLevel = $g_oCtx.Item("LogLevel")
	If $iLogLevel = $LOG_LEVEL_OFF Then Return

	; LogLevel = 메시지 최소 가중치 그대로 사용 (변환 불필요)
	Local $iMsgWeight
	Switch $sLevel
		Case "DEBUG"
			$iMsgWeight = $LOG_LEVEL_DEBUG
		Case "INFO"
			$iMsgWeight = $LOG_LEVEL_INFO
		Case "WARN"
			$iMsgWeight = $LOG_LEVEL_WARN
		Case "ERROR"
			$iMsgWeight = $LOG_LEVEL_ERROR
		Case Else
			$iMsgWeight = $LOG_LEVEL_INFO
	EndSwitch
	If $iMsgWeight < $iLogLevel Then Return

	Local $sLogFile = $g_oCtx.Item("LogFile")
	Local $iRotateSize = $g_oCtx.Item("Adv_LogRotateSize")   ; _Init_Context / _Load_Config 에서 이미 유효값 보정 완료

	If FileExists($sLogFile) And FileGetSize($sLogFile) > $iRotateSize Then
		If Not StringInStr(FileGetAttrib($sLogFile), "R") Then
			FileMove($sLogFile, $sLogFile & $LOG_OLD_SUFFIX, $FC_OVERWRITE)
		EndIf
	EndIf

	Local $sTime = @YEAR & "/" & @MON & "/" & @MDAY & " " & @HOUR & ":" & @MIN & ":" & @SEC
	Local $sLine = "[" & $sTime & "] [" & StringUpper($sLevel) & "] [" & $sSender & "] " & $sMsg

	Local $hFile
	Local $iTry = 0
	While $iTry < $LOG_RETRY_MAX
		$hFile = FileOpen($sLogFile, $FO_APPEND)
		If $hFile <> -1 Then
			FileWriteLine($hFile, $sLine)
			FileClose($hFile)
			Return
		EndIf
		Sleep($LOG_RETRY_DELAY_MS)
		$iTry += 1
	WEnd
	; 모든 재시도 실패 — DEBUG 모드(LogLevel=1)에서는 콘솔 출력으로 유실 방지
	If $iLogLevel = $LOG_LEVEL_DEBUG Then ConsoleWrite("[LOG_FALLBACK] " & $sLine & @LF)
EndFunc   ;==>_Log

; -------------------------------------------------------------------------------------------------
; Function: _GetAbsPath
; 상대 경로를 절대 경로로 변환 (DirBase = 실행 파일 폴더 기준). 이미 절대 경로(드라이브 문자 / UNC)이면 그대로 반환.
;   예) "Dat" → "C:\Tools\MIIIMEName\Dat",  "..\Common" → "C:\Tools\Common"
;   INI 에서 읽은 폴더 경로를 쓸 때 사용합니다.
; -------------------------------------------------------------------------------------------------
Func _GetAbsPath($sPath)
	If $sPath = "" Then Return ""
	If StringInStr($sPath, ":") Or StringLeft($sPath, 2) = "\\" Then Return $sPath

	Local $sBase = $g_oCtx.Exists("DirBase") ? $g_oCtx.Item("DirBase") : @ScriptDir

	If StringLeft($sPath, 1) = "\" Then
		Return _WinAPI_PathCanonicalize($sBase & $sPath)
	Else
		Return _WinAPI_PathCanonicalize($sBase & "\" & $sPath)
	EndIf
EndFunc   ;==>_GetAbsPath

; -------------------------------------------------------------------------------------------------
; Function: _GenerateUUID
; 고유 세션 ID 생성 (Scriptlet.TypeLib 의 GUID 에서 양쪽 중괄호 제거). 실패하면 날짜 + 난수로 대체.
;   _Init_Context 에서 호출되며, 로그 세션 헤더와 임시 폴더 이름 등에 쓸 수 있습니다.
; -------------------------------------------------------------------------------------------------
Func _GenerateUUID()
	Local $oObject = ObjCreate("Scriptlet.TypeLib")
	If IsObj($oObject) Then
		Return StringTrimRight(StringTrimLeft($oObject.Guid, $GUID_TRIM_LEN), $GUID_TRIM_LEN)
	Else
		Return @YEAR & @MON & @MDAY & @HOUR & @MIN & @SEC & "_" & Random($UUID_RAND_MIN, $UUID_RAND_MAX, 1)
	EndIf
EndFunc   ;==>_GenerateUUID

; -------------------------------------------------------------------------------------------------
; Function: _RobustMove
; 재시도를 통한 안정적인 파일 / 폴더 이동 (대상이 이미 있으면 덮어씀)
;   다른 프로세스가 잠깐 파일을 잡고 있어도 Adv_RetryLimit 회까지 Adv_RetryDelay ms 간격으로 다시 시도합니다.
;   반환: True = 이동 완료 (원본이 없는 경우도 True) / False = 끝내 실패
; -------------------------------------------------------------------------------------------------
Func _RobustMove($sSrc, $sDest)
	Local $iLimit = $g_oCtx.Item("Adv_RetryLimit")
	Local $iDelay = $g_oCtx.Item("Adv_RetryDelay")

	Local $iTry = 0
	While $iTry < $iLimit
		If Not FileExists($sSrc) Then Return True
		If StringInStr(FileGetAttrib($sSrc), "D") Then
			If DirMove($sSrc, $sDest, $FC_OVERWRITE) Then Return True
		Else
			If FileMove($sSrc, $sDest, $FC_OVERWRITE) Then Return True
		EndIf
		Sleep($iDelay)
		$iTry += 1
	WEnd
	Return False
EndFunc   ;==>_RobustMove

; -------------------------------------------------------------------------------------------------
; Function: _RobustDelete
; 재시도를 통한 안정적인 파일 / 폴더 삭제
;   반환: True = 삭제 완료 (원래 없는 경우도 True) / False = 끝내 실패
;   ※ Junction / 심볼릭 링크 폴더는 DirRemove 대신 _RemoveDirectoryNative 가 필요할 수 있습니다. (MHL 의 [2] 참고)
; -------------------------------------------------------------------------------------------------
Func _RobustDelete($sTarget)
	Local $iLimit = $g_oCtx.Item("Adv_RetryLimit")
	Local $iDelay = $g_oCtx.Item("Adv_RetryDelay")

	Local $iTry = 0
	While $iTry < $iLimit
		If Not FileExists($sTarget) Then Return True
		If StringInStr(FileGetAttrib($sTarget), "D") Then
			If DirRemove($sTarget, 1) Then Return True
		Else
			If FileDelete($sTarget) Then Return True
		EndIf
		Sleep($iDelay)
		$iTry += 1
	WEnd
	Return False
EndFunc   ;==>_RobustDelete

; -------------------------------------------------------------------------------------------------
; Function: _GetProcessPath
; PID 로 프로세스의 실행 파일 전체 경로를 구함. 권한이 없거나 프로세스가 없으면 "" 반환.
;   (ProcessList 는 경로를 주지 않으므로, "같은 이름의 다른 프로그램" 을 구분할 때 사용)
; -------------------------------------------------------------------------------------------------
Func _GetProcessPath($iPid)
	Local $aOpen = DllCall("kernel32.dll", "handle", "OpenProcess", "dword", $PROC_QUERY_LIMITED, "bool", 0, "dword", $iPid)
	If @error Or $aOpen[0] = 0 Then Return ""
	Local $tBuf = DllStructCreate("wchar[" & $PATH_BUF_LEN & "]")
	Local $tSize = DllStructCreate("dword")
	DllStructSetData($tSize, 1, $PATH_BUF_LEN)
	DllCall("kernel32.dll", "bool", "QueryFullProcessImageNameW", "handle", $aOpen[0], "dword", 0, "struct*", $tBuf, "struct*", $tSize)
	DllCall("kernel32.dll", "bool", "CloseHandle", "handle", $aOpen[0])
	Return DllStructGetData($tBuf, 1)
EndFunc   ;==>_GetProcessPath

; =================================================================================================
; [8-2] 공용 기반 / 테마  (MIIIME 다크·각진 테마 함수 블록)
;   참고: MIIIMEGuide_DarkSquareTheme.md (규칙과 이유). 코드의 정본은 이 구역입니다.
;
;   [꼭 지킬 규칙 요약]
;   - Label 에는 GUICtrlSetFont 를 절대 쓰지 않습니다. (리페인트 때 글자색이 검정으로 바뀌는 원인)
;   - 버튼은 _DisableTheme 를 적용한 뒤에는 GUICtrlSetColor / GUICtrlSetFont 를 쓰지 않습니다.
;   - GUISetFont / GUISetBkColor 에는 항상 창 핸들을 명시합니다.
;   - Input 컨트롤이 있는 창에는 GUISetFont 를 쓰지 않습니다. (입력창 렌더링 오류) Input 이 없는 창(메시지 창 등)은 사용 가능.
;   - 메시지 창처럼 작은 창은 BitOR($WS_CAPTION, $WS_POPUP) 스타일을 씁니다.
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _ApplySquareCorners
; Win11 의 둥근 창 모서리를 각지게 강제 설정 (Win10 에서는 아무 영향 없음)
;   $hWnd : GUICreate 가 돌려준 창 핸들
; -------------------------------------------------------------------------------------------------
Func _ApplySquareCorners($hWnd)
	DllCall("dwmapi.dll", "long", "DwmSetWindowAttribute", _
			"hwnd", $hWnd, _
			"dword", $MY_DWMWA_CORNER, _
			"dword*", $DWMWCP_DONOTROUND, _
			"dword", $SIZEOF_DWORD)
EndFunc   ;==>_ApplySquareCorners

; -------------------------------------------------------------------------------------------------
; Function: _DisableTheme
; UxTheme(Fluent / 라운딩 효과) 제거 → 각진 클래식 스타일 강제
;   $hCtrl : GUICtrlGetHandle(컨트롤) 로 얻은 핸들. 버튼 / Input / ListView 등에 적용.
; -------------------------------------------------------------------------------------------------
Func _DisableTheme($hCtrl)
	DllCall("uxtheme.dll", "int", "SetWindowTheme", _
			"hwnd", $hCtrl, _
			"wstr", "", _
			"wstr", "")
EndFunc   ;==>_DisableTheme

; -------------------------------------------------------------------------------------------------
; Function: _MsgBoxSquare
; 다크·각진 메시지 창 (기본 MsgBox 대체). OK 버튼 / 닫기 버튼으로만 닫힙니다.
;   $iType  : $MB_ICONERROR(16)=에러(빨강), $MB_ICONWARNING(48)=경고(노랑), $MB_ICONINFORMATION(64)=정보(밝은 회색)
;   $sTitle : 창 제목 (보통 $g_oCtx.Item("ToolName"))
;   $sText  : 본문 (영어). 줄바꿈은 @CRLF
;   ※ $g_oCtx 생성 실패 같은 초기 오류에도 쓰이므로 $g_oCtx 에 의존하지 않습니다.
; -------------------------------------------------------------------------------------------------
Func _MsgBoxSquare($iType, $sTitle, $sText)
	Local $hMsgGUI = GUICreate($sTitle, $MSGBOX_W, $MSGBOX_H, -1, -1, BitOR($WS_CAPTION, $WS_POPUP), $WS_EX_TOPMOST)
	GUISetFont(10, 400, 0, "", $hMsgGUI)  ; 창 핸들 명시 — Label 에 GUICtrlSetFont 절대 금지
	GUISetBkColor($THEME_BG, $hMsgGUI)    ; 창 핸들 명시
	_ApplySquareCorners($hMsgGUI)

	Local $iTextColor = $THEME_TEXT
	If $iType = $MB_ICONERROR Then $iTextColor = $THEME_ERROR
	If $iType = $MB_ICONWARNING Then $iTextColor = $THEME_WARN

	Local $lblMsg = GUICtrlCreateLabel($sText, $MSGBOX_MARGIN, $MSGBOX_MARGIN, $MSGBOX_LBL_W, $MSGBOX_LBL_H)
	GUICtrlSetColor($lblMsg, $iTextColor)
	GUICtrlSetBkColor($lblMsg, $THEME_BG)
	; GUICtrlSetFont 호출 금지 — 리페인트 시 WM_CTLCOLORSTATIC 색상 조회 실패로
	;                             텍스트가 검정(0x000000)으로 렌더링되는 원인

	Local $btnOk = GUICtrlCreateButton("OK", ($MSGBOX_W - $MSGBOX_BTN_W) / 2, $MSGBOX_BTN_Y, $MSGBOX_BTN_W, $MSGBOX_BTN_H)
	_DisableTheme(GUICtrlGetHandle($btnOk))
	GUICtrlSetState($btnOk, $GUI_FOCUS)

	GUISetState(@SW_SHOW, $hMsgGUI)
	While 1
		Local $mMsg = GUIGetMsg()
		If $mMsg = $GUI_EVENT_CLOSE Or $mMsg = $btnOk Then ExitLoop
	WEnd
	GUIDelete($hMsgGUI)
EndFunc   ;==>_MsgBoxSquare

; -------------------------------------------------------------------------------------------------
; Function: _MsgBoxYesNo
; 다크·각진 Yes/No 메시지 창 (_MsgBoxSquare 의 Yes/No 변형)
;   $iType : $MB_ICONERROR(16)=에러(빨강), $MB_ICONWARNING(48)=경고(노랑), $MB_ICONINFORMATION(64)=정보(밝은 회색)
;   반환값 : $IDYES(6) = Yes 선택, $IDNO(7) = No 선택 (창 닫기 버튼은 No 와 동일하게 처리)
;   사용 예: If _MsgBoxYesNo($MB_ICONWARNING, $g_oCtx.Item("ToolName"), "Continue?") = $IDNO Then Exit
; -------------------------------------------------------------------------------------------------
Func _MsgBoxYesNo($iType, $sTitle, $sText)
	Local $hMsgGUI = GUICreate($sTitle, $MSGBOX_W, $MSGBOX_H, -1, -1, BitOR($WS_CAPTION, $WS_POPUP), $WS_EX_TOPMOST)
	GUISetFont(10, 400, 0, "", $hMsgGUI)
	GUISetBkColor($THEME_BG, $hMsgGUI)
	_ApplySquareCorners($hMsgGUI)

	Local $iTextColor = $THEME_TEXT
	If $iType = $MB_ICONERROR Then $iTextColor = $THEME_ERROR
	If $iType = $MB_ICONWARNING Then $iTextColor = $THEME_WARN

	Local $lblMsg = GUICtrlCreateLabel($sText, $MSGBOX_MARGIN, $MSGBOX_MARGIN, $MSGBOX_LBL_W, $MSGBOX_LBL_H)
	GUICtrlSetColor($lblMsg, $iTextColor)
	GUICtrlSetBkColor($lblMsg, $THEME_BG)

	; Yes / No 버튼을 중앙 배치
	Local $iTotalBtnW = $MSGBOX_YESNO_BTNW * 2 + $MSGBOX_YESNO_GAP
	Local $iBtnStartX = ($MSGBOX_W - $iTotalBtnW) / 2
	Local $btnYes = GUICtrlCreateButton("Yes", $iBtnStartX, $MSGBOX_BTN_Y, $MSGBOX_YESNO_BTNW, $MSGBOX_BTN_H)
	Local $btnNo = GUICtrlCreateButton("No", $iBtnStartX + $MSGBOX_YESNO_BTNW + $MSGBOX_YESNO_GAP, $MSGBOX_BTN_Y, $MSGBOX_YESNO_BTNW, $MSGBOX_BTN_H)
	_DisableTheme(GUICtrlGetHandle($btnYes))
	_DisableTheme(GUICtrlGetHandle($btnNo))
	GUICtrlSetState($btnYes, $GUI_FOCUS)

	GUISetState(@SW_SHOW, $hMsgGUI)
	Local $iResult = $IDNO
	While 1
		Local $mMsg = GUIGetMsg()
		If $mMsg = $GUI_EVENT_CLOSE Or $mMsg = $btnNo Then
			$iResult = $IDNO
			ExitLoop
		EndIf
		If $mMsg = $btnYes Then
			$iResult = $IDYES
			ExitLoop
		EndIf
	WEnd
	GUIDelete($hMsgGUI)
	Return $iResult
EndFunc   ;==>_MsgBoxYesNo

; >>>>> [OPTIONAL: GUI] BEGIN  (GUI 가 없는 도구는 BEGIN ~ END 전체 삭제) >>>>>
; -------------------------------------------------------------------------------------------------
; Function: _SetInputPadding
; 입력창(Input)의 텍스트 수직 위치를 조정합니다. (EM_SETRECT 로 텍스트 영역을 지정)
;   $hInput      : GUICtrlGetHandle(입력창)
;   $iWidth      : 입력창 너비 (GUICtrlCreateInput 에 준 w)
;   $iHeight     : 입력창 높이 (GUICtrlCreateInput 에 준 h). Bottom 값으로 쓰이므로 반드시 실제 높이와 같아야 합니다.
;   $iTopPadding : 위쪽 여백 (수직 위치 조정용. 일반적으로 $INPUT_PAD_TOP)
;   ※ Bottom 을 줄여서 보정하지 마세요. (텍스트 영역 밖을 클릭하면 커서가 표시되지 않음) 수직 위치는 Top 으로만 조정합니다.
;   ※ 입력창은 $ES_MULTILINE 스타일로 만들어야 EM_SETRECT 가 적용됩니다. 호출 전에 _DisableTheme 를 먼저 적용하세요.
;   ※ 입력창이 있는 창에는 GUISetFont 를 쓰지 않습니다. (글꼴은 컨트롤 단위로 지정)
;   사용 예:
;     Local $inp = GUICtrlCreateInput("text", 20, 60, 360, 25, BitOR($GUI_SS_DEFAULT_INPUT, $ES_MULTILINE))
;     _DisableTheme(GUICtrlGetHandle($inp))
;     _SetInputPadding(GUICtrlGetHandle($inp), 360, 25, $INPUT_PAD_TOP)
; -------------------------------------------------------------------------------------------------
Func _SetInputPadding($hInput, $iWidth, $iHeight, $iTopPadding)
	Local $tRect = DllStructCreate($tagRECT)
	DllStructSetData($tRect, "Left", $INPUT_PAD_LEFT)
	DllStructSetData($tRect, "Top", $iTopPadding)
	DllStructSetData($tRect, "Right", $iWidth - $INPUT_PAD_LEFT)
	DllStructSetData($tRect, "Bottom", $iHeight)   ; 입력창 높이와 반드시 동일하게 유지
	_SendMessage($hInput, $EM_SETRECT, 0, DllStructGetPtr($tRect))
EndFunc   ;==>_SetInputPadding
; <<<<< [OPTIONAL: GUI] END <<<<<

; >>>>> [OPTIONAL: GUI] BEGIN  (GUI 가 없는 도구는 BEGIN ~ END 전체 삭제) >>>>>
; =================================================================================================
; [8-5] 공용 기반 / GUI 공통  (버튼 클릭 후 눌린 표시 해제. MIIIMEGuide_DarkSquareTheme.md 5-7)
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _Input_CursorEnd
; 입력칸에 SetFocus 로 직접 포커스를 주고 커서를 끝에 둠 (전체 선택 방지)
; -------------------------------------------------------------------------------------------------
Func _Input_CursorEnd($idInput)
	Local $hInput = GUICtrlGetHandle($idInput)
	DllCall("user32.dll", "hwnd", "SetFocus", "hwnd", $hInput)
	Local $iLen = StringLen(GUICtrlRead($idInput))
	_GUICtrlEdit_SetSel($hInput, $iLen, $iLen)
EndFunc   ;==>_Input_CursorEnd

; -------------------------------------------------------------------------------------------------
; Function: _Btn_Release
; 클릭 후 버튼에 남는 눌린 테두리를 해제
;   $idBtn  : 버튼 컨트롤 ID
;   $iStyle : 그 버튼의 원래 스타일. 일반 버튼은 $MY_BS_PUSHBUTTON, $BS_LEFT 등을 쓴 버튼은 그 값을 지정
; -------------------------------------------------------------------------------------------------
Func _Btn_Release($idBtn, $iStyle)
	GUICtrlSendMsg($idBtn, $MY_BM_SETSTYLE, $iStyle, $MY_BTN_REDRAW)
EndFunc   ;==>_Btn_Release
; <<<<< [OPTIONAL: GUI] END <<<<<


; =================================================================================================
; [2] 설정 항목 표 / 검증  ([General] [Layout])
;   설정 항목은 상단 [Constants] 의 $FLD_* 표 하나로 관리합니다. (INI 읽기 / 기본 INI 생성 / 설정 창 공통)
;   새 항목을 추가할 때: ① $FLD_ 상수 한 줄 ② 아래 _Fields 목록에 추가 ③ _FFmpeg_BuildCmd 에 옵션 연결
;                        ④ MIIIME Snapshot Creator_Guide.ini / Readme 갱신
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _Fields
; 설정 항목 표를 2차원 배열로 돌려줍니다. 배열 순서 = 설정 창의 행 순서 = 기본 INI 의 키 순서.
;   열 번호는 $F_SEC / $F_KEY / $F_TYPE / $F_DEF / $F_MIN / $F_MAX / $F_LABEL / $F_PAGE
; -------------------------------------------------------------------------------------------------
Func _Fields()
	Local $aDef = [$FLD_SAVEPATH, $FLD_FORMAT, $FLD_SUFFIX, $FLD_JPGQ, $FLD_PNGC, $FLD_OVERWRITE, $FLD_SHOWMSG, _
			$FLD_COLUMNS, $FLD_ROWS, $FLD_WIDTH, $FLD_FIRSTFRAME, $FLD_BGCOLOR, $FLD_TIMESTAMP]
	Local $iCnt = UBound($aDef)
	Local $aF[$iCnt][$F_COLS]
	Local $aPart
	Local $i
	Local $c
	For $i = 0 To $iCnt - 1
		$aPart = StringSplit($aDef[$i], $FLD_SEP, $STR_NOCOUNT)
		For $c = 0 To $F_COLS - 1
			$aF[$i][$c] = $aPart[$c]
		Next
	Next
	Return $aF
EndFunc   ;==>_Fields

; -------------------------------------------------------------------------------------------------
; Function: _Field_CtxKey
; 표의 $i 번째 항목의 $g_oCtx 키 이름 ("섹션_키")
; -------------------------------------------------------------------------------------------------
Func _Field_CtxKey(ByRef $aF, $i)
	Return $aF[$i][$F_SEC] & "_" & $aF[$i][$F_KEY]
EndFunc   ;==>_Field_CtxKey

; -------------------------------------------------------------------------------------------------
; Function: _Fields_SetDefaults
; 모든 설정 항목을 기본값으로 $g_oCtx 에 넣습니다. (_Init_Context 에서 호출. INI 는 이후 _Load_Settings 이 덮어씀)
; -------------------------------------------------------------------------------------------------
Func _Fields_SetDefaults()
	Local $aF = _Fields()
	Local $i
	For $i = 0 To UBound($aF) - 1
		$g_oCtx.Item(_Field_CtxKey($aF, $i)) = $aF[$i][$F_DEF]
	Next
EndFunc   ;==>_Fields_SetDefaults

; -------------------------------------------------------------------------------------------------
; Function: _Field_Normalize
; 입력값을 종류에 맞게 검사하고 정리한 문자열을 돌려줍니다.
;   $bClamp : True = 범위를 벗어나면 최소 / 최대로 보정 (INI 읽기용), False = 오류로 처리 (설정 창 저장용)
;   빈 값은 기본값을 돌려줍니다. (기본값이 빈 항목은 "사용 안 함")
;   @error : 0 = 정상, 1 = 형식 오류, 2 = 범위 오류.  오류일 때 반환값은 기본값.
; -------------------------------------------------------------------------------------------------
Func _Field_Normalize(ByRef $aF, $i, $sRaw, $bClamp)
	Local $sType = $aF[$i][$F_TYPE]
	Local $sDef = $aF[$i][$F_DEF]
	Local $sMin = $aF[$i][$F_MIN]
	Local $sMax = $aF[$i][$F_MAX]
	Local $sOut = $sDef
	Local $iErr = 0
	Local $nVal

	$sRaw = StringStripWS(StringReplace(StringReplace($sRaw, @CR, ""), @LF, ""), $STR_STRIPLEADING + $STR_STRIPTRAILING)
	If $sRaw = "" Then Return SetError(0, 0, $sDef)

	Switch $sType
		Case $FT_BOOL
			If $sRaw = "0" Or $sRaw = "1" Then
				$sOut = $sRaw
			Else
				$iErr = 1
			EndIf

		Case $FT_INT, $FT_FLOAT
			Local $bFormatOk
			If $sType = $FT_INT Then
				$bFormatOk = StringRegExp($sRaw, $RE_INT)
			Else
				$bFormatOk = StringRegExp($sRaw, $RE_FLOAT)
			EndIf
			If Not $bFormatOk Then
				$iErr = 1
			Else
				$nVal = Number($sRaw)
				If $nVal < Number($sMin) Then
					If $bClamp Then
						$nVal = Number($sMin)
					Else
						$iErr = 2
					EndIf
				ElseIf $nVal > Number($sMax) Then
					If $bClamp Then
						$nVal = Number($sMax)
					Else
						$iErr = 2
					EndIf
				EndIf
				If $iErr = 0 Then
					If $sType = $FT_INT Then
						$sOut = String(Int($nVal))
					ElseIf $nVal = Number($sRaw) Then
						$sOut = $sRaw
					Else
						$sOut = String($nVal)
					EndIf
				EndIf
			EndIf

		Case $FT_COLOR
			$sRaw = StringRegExpReplace($sRaw, $RE_COLOR_PREFIX, "")
			If StringRegExp($sRaw, $RE_COLOR) Then
				$sOut = StringUpper($sRaw)
			Else
				$iErr = 1
			EndIf

		Case $FT_TEXT
			$sRaw = StringReplace($sRaw, $QUOTE, "")   ; 명령줄이 깨지지 않도록 따옴표 제거
			If StringLen($sRaw) > Number($sMax) Then
				If $bClamp Then
					$sOut = StringLeft($sRaw, Number($sMax))
				Else
					$iErr = 2
				EndIf
			Else
				$sOut = $sRaw
			EndIf
		Case $FT_STAMP
			$sOut = $sRaw   ; INI 의 잘못된 값은 그대로 두고 실행 때 WARN 로그를 남김 (타임스탬프만 생략)
			If Not $bClamp Then
				_Stamp_Parse($sRaw)
				If @error Then $iErr = 1
			EndIf
	EndSwitch

	Return SetError($iErr, 0, $sOut)
EndFunc   ;==>_Field_Normalize

; -------------------------------------------------------------------------------------------------
; Function: _Field_Hint
; 설정 창에서 잘못된 값을 넣었을 때 보여줄 허용 범위 안내 문장
; -------------------------------------------------------------------------------------------------
Func _Field_Hint(ByRef $aF, $i)
	Switch $aF[$i][$F_TYPE]
		Case $FT_INT, $FT_FLOAT
			Return "Allowed range: " & $aF[$i][$F_MIN] & " to " & $aF[$i][$F_MAX]
		Case $FT_COLOR
			Return "Use 6 hex digits (RRGGBB)."
		Case $FT_STAMP
			Return "font.ttf|size|color|l/c/r|s/o  (font file in Windows\Fonts)"
		Case $FT_TEXT
			Return "Up to " & $aF[$i][$F_MAX] & " characters."
	EndSwitch
	Return ""
EndFunc   ;==>_Field_Hint

; -------------------------------------------------------------------------------------------------
; Function: _Load_Settings
; INI 에서 설정 항목 표의 모든 항목을 읽어 $g_oCtx 에 저장합니다. (잘못된 값은 보정하거나 기본값으로 되돌림)
;   _Load_Config 와 설정 창 저장 후에 호출됩니다.
; -------------------------------------------------------------------------------------------------
Func _Load_Settings()
	Local $sIni = $g_oCtx.Item("IniFile")
	Local $aF = _Fields()
	Local $i
	Local $sRaw
	Local $sVal
	For $i = 0 To UBound($aF) - 1
		$sRaw = IniRead($sIni, $aF[$i][$F_SEC], $aF[$i][$F_KEY], $aF[$i][$F_DEF])
		$sVal = _Field_Normalize($aF, $i, $sRaw, True)   ; 오류 시에는 기본값이 돌아옴
		$g_oCtx.Item(_Field_CtxKey($aF, $i)) = $sVal
	Next
EndFunc   ;==>_Load_Settings

; -------------------------------------------------------------------------------------------------
; Function: _Create_DefaultIni
; INI 가 없을 때 기본값으로 새로 만듭니다. (맨 위 주석 + 섹션 사이 빈 줄 = MIIIME Snapshot Creator_Guide.ini 형식) 섹션 순서: [Options] → [General] → [Layout] → [Advanced]
;   (INI 는 IniWrite 가 시스템 기본 코드페이지(ANSI)로 저장)
; -------------------------------------------------------------------------------------------------
Func _Create_DefaultIni()
	Local $sIni = $g_oCtx.Item("IniFile")
	Local $aF = _Fields()
	Local $sPrev = ""
	Local $i
	Local $hFile = FileOpen($sIni, $FO_OVERWRITE)   ; ANSI 로 저장 (IniRead 가 한글 주석 / 값을 읽도록)
	If $hFile = -1 Then Return

	FileWriteLine($hFile, $INI_HEADER_1)
	FileWriteLine($hFile, $INI_HEADER_2)
	FileWriteLine($hFile, $INI_HEADER_VER & $APP_VERSION)
	FileWriteLine($hFile, "")
	FileWriteLine($hFile, "[" & $INI_SEC_OPTIONS & "]")
	FileWriteLine($hFile, "LogLevel=" & $LOG_DEFAULT_LEVEL)
	For $i = 0 To UBound($aF) - 1   ; 표 순서 = [General] → [Layout]. 섹션이 바뀌면 빈 줄 + 섹션명
		If $aF[$i][$F_SEC] <> $sPrev Then
			$sPrev = $aF[$i][$F_SEC]
			FileWriteLine($hFile, "")
			FileWriteLine($hFile, "[" & $sPrev & "]")
		EndIf
		FileWriteLine($hFile, $aF[$i][$F_KEY] & "=" & $aF[$i][$F_DEF])
	Next
	FileWriteLine($hFile, "")
	FileWriteLine($hFile, "[" & $INI_SEC_ADVANCED & "]")
	FileWriteLine($hFile, "LogRotationSize=" & $LOG_ROTATE_DEFAULT)
	FileWriteLine($hFile, "RetryLimit=" & $DEF_RETRY_LIMIT)
	FileWriteLine($hFile, "RetryDelay=" & $DEF_RETRY_DELAY_MS)
	FileWriteLine($hFile, "SeekMinDuration=" & $DEF_SEEK_MIN_DUR)
	FileClose($hFile)
EndFunc   ;==>_Create_DefaultIni

; =================================================================================================
; [3] ffmpeg 명령 조립 / 출력 경로
;   ffmpeg 명령줄은 _FFmpeg_BuildCmd 에서만 만듭니다. 경로는 항상 따옴표로 감쌉니다.
;   영상 길이는 ffprobe 없이 "ffmpeg -i" 의 Duration 을 읽어 얻습니다. (App\ffmpeg\ffmpeg.exe 한 개만 필요)
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _Quote
; 문자열을 따옴표로 감쌈 (공백 / 한글 / 특수문자 경로 대응)
; -------------------------------------------------------------------------------------------------
Func _Quote($sText)
	Return $QUOTE & $sText & $QUOTE
EndFunc   ;==>_Quote

; -------------------------------------------------------------------------------------------------
; Function: _Snap_SaveDir
; [General] SavePath 를 절대 경로로 변환해 돌려줌. 비어 있으면 "" (동영상과 같은 폴더).
;   끝의 \ 는 제거합니다. ("경로\" 를 따옴표로 감싸면 \" 가 따옴표 이스케이프로 해석되어 명령줄이 깨짐)
; -------------------------------------------------------------------------------------------------
Func _Snap_SaveDir()
	Local $sDir = $g_oCtx.Item("General_SavePath")
	If $sDir = "" Then Return ""
	Return StringRegExpReplace(_GetAbsPath($sDir), $RE_TRAIL_SLASH, "")
EndFunc   ;==>_Snap_SaveDir

; -------------------------------------------------------------------------------------------------
; Function: _Snap_Formats
; General OutputFormat 을 jpg / png / all 중 하나로 정리해 돌려줌. 알 수 없는 값이나 빈 값은 jpg.
;   ("jpg, png" 처럼 둘 다 적혀 있으면 all)
; -------------------------------------------------------------------------------------------------
Func _Snap_Formats()
	Local $sFmt = StringLower($g_oCtx.Item("General_OutputFormat"))
	Local $bJpg = ($sFmt = $FMT_ALL Or StringInStr($sFmt, $FMT_JPG) > 0 Or StringInStr($sFmt, "jpeg") > 0)
	Local $bPng = ($sFmt = $FMT_ALL Or StringInStr($sFmt, $FMT_PNG) > 0)
	If $bJpg And $bPng Then Return $FMT_ALL
	If $bPng Then Return $FMT_PNG
	Return $FMT_JPG
EndFunc   ;==>_Snap_Formats

; -------------------------------------------------------------------------------------------------
; Function: _Snap_OutputPath
; 결과 파일 경로 = (저장 폴더 또는 동영상 폴더) \ 동영상 이름(확장자 제외) + 접미사 + . + 확장자
;   예) D:\Movies\a.mp4 + _s + jpg → D:\Movies\a_s.jpg   (결과 확인과 "덮어쓰기 끔" 판정에 사용)
; -------------------------------------------------------------------------------------------------
Func _Snap_OutputPath($sMovie, $sExt)
	Local $sDrv = ""
	Local $sDir = ""
	Local $sName = ""
	Local $sMovieExt = ""
	_PathSplit($sMovie, $sDrv, $sDir, $sName, $sMovieExt)
	Local $sOutDir = _Snap_SaveDir()
	If $sOutDir = "" Then $sOutDir = StringRegExpReplace($sDrv & $sDir, $RE_TRAIL_SLASH, "")
	Return $sOutDir & "\" & $sName & $g_oCtx.Item("General_OutputSuffix") & "." & $sExt
EndFunc   ;==>_Snap_OutputPath

; -------------------------------------------------------------------------------------------------
; Function: _FFmpeg_GetDurationSec
; ffmpeg -i 의 stderr "Duration:" 을 읽어 영상 길이(초)를 돌려줌.
;   실패하면 $SNAP_DUR_DEFAULT 를 돌려주고 @error = 1 (WARN 로그를 남김). 호출한 쪽은 이 경우 빠른 방식을 쓰지 않음.
; -------------------------------------------------------------------------------------------------
Func _FFmpeg_GetDurationSec($sFfmpeg, $sMovie)
	Local $iPid = Run(_Quote($sFfmpeg) & " -hide_banner -i " & _Quote($sMovie), @ScriptDir & $FFMPEG_DIR_REL, @SW_HIDE, $STDERR_CHILD)
	If $iPid = 0 Then
		_Log("MSC", "[Run] Could not read duration (ffmpeg did not start). Using default: " & $SNAP_DUR_DEFAULT & " s. Code: " & $ERR_LAUNCH_FAILED, "WARN")
		Return SetError(1, 0, $SNAP_DUR_DEFAULT)
	EndIf
	Local $sOut = ""
	Local $sChunk
	While ProcessExists($iPid)
		$sChunk = StderrRead($iPid)
		If Not @error And $sChunk <> "" Then $sOut &= $sChunk
		Sleep(10)
	WEnd
	$sChunk = StderrRead($iPid)
	If Not @error And $sChunk <> "" Then $sOut &= $sChunk

	Local $aMatch = StringRegExp($sOut, "Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", $STR_REGEXPARRAYMATCH)
	If @error Or UBound($aMatch) < 3 Then
		_Log("MSC", "[Run] Duration not found. Using default: " & $SNAP_DUR_DEFAULT & " s. File: " & $sMovie, "WARN")
		Return SetError(1, 0, $SNAP_DUR_DEFAULT)
	EndIf
	Local $fDur = Number($aMatch[0]) * 3600 + Number($aMatch[1]) * 60 + Number($aMatch[2])
	If $fDur <= $SNAP_DUR_MIN Then
		_Log("MSC", "[Run] Duration too short (" & $fDur & " s). Using default: " & $SNAP_DUR_DEFAULT & " s. File: " & $sMovie, "WARN")
		Return SetError(1, 0, $SNAP_DUR_DEFAULT)
	EndIf
	Return SetError(0, 0, $fDur)
EndFunc   ;==>_FFmpeg_GetDurationSec

; -------------------------------------------------------------------------------------------------
; Function: _Stamp_Parse
; "글꼴파일|크기|색상|정렬|효과" 를 배열($STAMP_F_*)로 돌려줌. 뒤 항목은 생략 가능 (기본값 사용).
;   @error = 1 : 값이 비었거나 형식이 잘못되었거나 글꼴 파일이 없음
; -------------------------------------------------------------------------------------------------
Func _Stamp_Parse($sRaw)
	Local $aPart = StringSplit($sRaw, $FLD_SEP, $STR_NOCOUNT)
	If UBound($aPart) > $STAMP_FIELDS Then Return SetError(1, 0, 0)
	Local $aOut[$STAMP_FIELDS] = ["", $STAMP_SIZE_DEF, $STAMP_COLOR_DEF, $STAMP_ALIGN_RIGHT, ""]
	Local $i
	Local $sVal
	For $i = 0 To UBound($aPart) - 1
		$sVal = StringStripWS($aPart[$i], $STR_STRIPLEADING + $STR_STRIPTRAILING)
		If $sVal <> "" Then $aOut[$i] = $sVal
	Next
	If Not StringRegExp($aOut[$STAMP_F_FONT], $RE_STAMP_FONT) Then Return SetError(1, 0, 0)
	If Not FileExists(@WindowsDir & $STAMP_FONT_DIR & $aOut[$STAMP_F_FONT]) Then Return SetError(1, 0, 0)
	If Not StringRegExp($aOut[$STAMP_F_SIZE], $RE_INT) Then Return SetError(1, 0, 0)
	If Number($aOut[$STAMP_F_SIZE]) < $STAMP_SIZE_MIN Or Number($aOut[$STAMP_F_SIZE]) > $STAMP_SIZE_MAX Then Return SetError(1, 0, 0)
	$aOut[$STAMP_F_COLOR] = StringRegExpReplace($aOut[$STAMP_F_COLOR], $RE_COLOR_PREFIX, "")
	If Not StringRegExp($aOut[$STAMP_F_COLOR], $RE_COLOR) Then Return SetError(1, 0, 0)
	Switch $aOut[$STAMP_F_ALIGN]
		Case $STAMP_ALIGN_LEFT, $STAMP_ALIGN_CENTER, $STAMP_ALIGN_RIGHT
		Case Else
			Return SetError(1, 0, 0)
	EndSwitch
	Switch $aOut[$STAMP_F_FX]
		Case "", $STAMP_FX_SHADOW, $STAMP_FX_OUTLINE
		Case Else
			Return SetError(1, 0, 0)
	EndSwitch
	Return SetError(0, 0, $aOut)
EndFunc   ;==>_Stamp_Parse

; -------------------------------------------------------------------------------------------------
; Function: _Stamp_Filter
; 칸 하나에 시각(HH:MM:SS.ss)을 찍는 drawtext 필터 (앞에 , 포함). 사용 안 함 / 잘못된 값이면 "".
;   $sOffset : 필터의 t 에 더할 초. 화면 시각 = t + $sOffset
; -------------------------------------------------------------------------------------------------
Func _Stamp_Filter($aStamp, $sOffset)
	If Not IsArray($aStamp) Then Return ""
	Local $sC = "floor((t+" & $sOffset & ")*100+0.5)"   ; 1/100 초 단위로 반올림한 시각
	; 필터 문법상 글자 속의 : 는 \: 로 써야 함
	Local $sText = "%{eif\:floor(" & $sC & "/360000)\:d\:2}\:" & _
			"%{eif\:mod(floor(" & $sC & "/6000),60)\:d\:2}\:" & _
			"%{eif\:mod(floor(" & $sC & "/100),60)\:d\:2}." & _
			"%{eif\:mod(" & $sC & ",100)\:d\:2}"
	Local $sFontPath = StringReplace(StringReplace(@WindowsDir & $STAMP_FONT_DIR & $aStamp[$STAMP_F_FONT], "\", "/"), ":", "\:")
	Local $sX = "w-text_w-" & $STAMP_MARGIN
	If $aStamp[$STAMP_F_ALIGN] = $STAMP_ALIGN_LEFT Then $sX = $STAMP_MARGIN
	If $aStamp[$STAMP_F_ALIGN] = $STAMP_ALIGN_CENTER Then $sX = "(w-text_w)/2"
	Local $sOut = ",drawtext=fontfile='" & $sFontPath & "':text='" & $sText & "':fontsize=" & $aStamp[$STAMP_F_SIZE] & _
			":fontcolor=0x" & $aStamp[$STAMP_F_COLOR] & ":x=" & $sX & ":y=h-text_h-" & $STAMP_MARGIN
	If $aStamp[$STAMP_F_FX] = $STAMP_FX_SHADOW Then $sOut &= ":shadowx=" & $STAMP_SHADOW_PX & ":shadowy=" & $STAMP_SHADOW_PX & ":shadowcolor=" & $STAMP_FX_COLOR
	If $aStamp[$STAMP_F_FX] = $STAMP_FX_OUTLINE Then $sOut &= ":borderw=" & $STAMP_OUTLINE_PX & ":bordercolor=" & $STAMP_FX_COLOR
	Return $sOut
EndFunc   ;==>_Stamp_Filter

; -------------------------------------------------------------------------------------------------
; Function: _FFmpeg_BuildCmd
; INI 설정(ctx)으로 ffmpeg 명령줄 조립 → 시트 1장 (JPG / PNG). 처리 방식은 ctx "CurMode" 에 기록함.
;   $sJpgOut / $sPngOut : 만들 결과 파일 경로. 필요 없는 형식은 "" 로 넘김. (둘 다 있으면 한 번의 실행으로 두 파일 생성)
;   $bForceFps          : True 면 항상 느린 방식 (빠른 방식이 실패했을 때의 재시도용)
;   촬영 시각 (길이 D, 칸 수 N):  FirstFrame=0 → (k + 0.5) x D / N   (구간의 가운데)
;                                 FirstFrame=1 → k x D / N            (첫 장 = 0초 = 첫 프레임)
;   [빠른 방식 seek] 칸마다 "-ss 시각 -t 길이 -i 파일" 입력을 따로 열어 그 시각의 첫 프레임 1장만 읽고, concat → tile 로 합침.
;                   영상 길이와 상관없이 빠름. 조건: 길이를 읽었고, 칸 수 <= $SNAP_SEEK_MAX_SHOTS, 길이 >= Adv_SeekMinDuration.
;                   (짧은 영상은 칸마다 영상을 여는 비용이 전체 디코딩보다 커서 느린 방식이 더 빠름)
;   [느린 방식 fps]  select 필터로 영상 전체를 디코딩하며 칸마다 해당 시각 직후의 첫 프레임을 추출. (FirstFrame=0 이면 -ss 로 한 칸의 절반만큼 건너뛰고 시작)
; -------------------------------------------------------------------------------------------------
Func _FFmpeg_BuildCmd($sFfmpeg, $sMovie, $sJpgOut, $sPngOut, $bForceFps = False)
	Local $iCols = Number($g_oCtx.Item("Layout_Columns"))
	Local $iRows = Number($g_oCtx.Item("Layout_Rows"))
	If $iCols < 1 Then $iCols = 1
	If $iRows < 1 Then $iRows = 1
	Local $iShots = $iCols * $iRows

	Local $fDur = _FFmpeg_GetDurationSec($sFfmpeg, $sMovie)
	Local $bDurOk = (@error = 0)
	Local $fStep = $fDur / $iShots
	Local $bFirst = ($g_oCtx.Item("Layout_FirstFrame") = "1")
	Local $fStart = 0
	If Not $bFirst Then $fStart = $fStep * $SNAP_MID_OFFSET

	Local $iTileW = Int(Number($g_oCtx.Item("Layout_Width")) / $iCols / 2) * 2   ; 타일 너비는 짝수로
	If $iTileW < $SNAP_TILE_MIN_W Then $iTileW = $SNAP_TILE_MIN_W

	Local $iJpgQ = Number($g_oCtx.Item("General_JpgQuality"))   ; 1~100 → ffmpeg -q:v 31~2
	If $iJpgQ < 1 Or $iJpgQ > 100 Then $iJpgQ = 90
	Local $iFFQ = Int(31 - (($iJpgQ - 1) / 99) * 29)
	If $iFFQ < 2 Then $iFFQ = 2
	If $iFFQ > 31 Then $iFFQ = 31

	Local $iPngC = Number($g_oCtx.Item("General_PngCompression"))
	If $iPngC < 0 Or $iPngC > 9 Then $iPngC = 6

	Local $sBg = $g_oCtx.Item("Layout_BgColor")   ; 프레임이 모자라 비는 칸에만 보임. 비어 있으면 기본색
	If $sBg = "" Then $sBg = $SNAP_BG_COLOR
	Local $sTile = "tile=" & $iCols & "x" & $iRows & ":color=0x" & $sBg

	Local $sMode = $MODE_FPS
	If Not $bForceFps And $bDurOk And $iShots <= $SNAP_SEEK_MAX_SHOTS And $fDur >= $g_oCtx.Item("Adv_SeekMinDuration") Then $sMode = $MODE_SEEK
	_Log("MSC", "[Run] Duration: " & Round($fDur, 1) & " s, shots: " & $iShots & ", seek min duration: " & $g_oCtx.Item("Adv_SeekMinDuration") & " s", "DEBUG")
	$g_oCtx.Item("CurMode") = $sMode

	Local $aStamp = 0
	Local $sStampRaw = $g_oCtx.Item("Layout_TimeStamp")
	If $sStampRaw <> "" Then
		$aStamp = _Stamp_Parse($sStampRaw)
		If @error Then _Log("MSC", "[Run] Invalid TimeStamp or font not found. Timestamp skipped: " & $sStampRaw, "WARN")
	EndIf

	Local $sIn = ""
	Local $sGraph = ""
	Local $sLabels = ""
	Local $k
	If $sMode = $MODE_SEEK Then
		For $k = 0 To $iShots - 1
			$sIn &= " -ss " & Round($fStart + $k * $fStep, $SNAP_TIME_DECIMALS) & " -t " & $SNAP_SEEK_LEN & " -i " & _Quote($sMovie)
			$sGraph &= "[" & $k & ":v]trim=end_frame=1,scale=" & $iTileW & ":-2:flags=lanczos,setsar=1" & _Stamp_Filter($aStamp, Round($fStart + $k * $fStep, $SNAP_TIME_DECIMALS)) & ",setpts=PTS-STARTPTS[v" & $k & "];"
			$sLabels &= "[v" & $k & "]"
		Next
		$sGraph &= $sLabels
		If $iShots > 1 Then $sGraph &= "concat=n=" & $iShots & ":v=1:a=0,"
		$sGraph &= $sTile
	Else
		If Not $bFirst Then $sIn = " -ss " & Round($fStart, $SNAP_TIME_DECIMALS)
		$sIn &= " -i " & _Quote($sMovie)
		$sGraph = "[0:v]select='gte(t,selected_n*" & Round($fStep, 6) & ")',scale=" & $iTileW & ":-2:flags=lanczos" & _Stamp_Filter($aStamp, Round($fStart, $SNAP_TIME_DECIMALS)) & "," & $sTile
	EndIf

	Local $sCmd = _Quote($sFfmpeg) & " -y -hide_banner -loglevel error" & $sIn & " -an -sn"
	If $sJpgOut <> "" And $sPngOut <> "" Then
		$sCmd &= " -filter_complex " & _Quote($sGraph & ",split=2[a][b]")
		$sCmd &= " -map " & _Quote("[a]") & " -frames:v 1 -update 1 -q:v " & $iFFQ & " " & _Quote($sJpgOut)
		$sCmd &= " -map " & _Quote("[b]") & " -frames:v 1 -update 1 -compression_level " & $iPngC & " " & _Quote($sPngOut)
	ElseIf $sJpgOut <> "" Then
		$sCmd &= " -filter_complex " & _Quote($sGraph & "[o]")
		$sCmd &= " -map " & _Quote("[o]") & " -frames:v 1 -update 1 -q:v " & $iFFQ & " " & _Quote($sJpgOut)
	Else
		$sCmd &= " -filter_complex " & _Quote($sGraph & "[o]")
		$sCmd &= " -map " & _Quote("[o]") & " -frames:v 1 -update 1 -compression_level " & $iPngC & " " & _Quote($sPngOut)
	EndIf
	Return $sCmd
EndFunc   ;==>_FFmpeg_BuildCmd

; =================================================================================================
; [4] 작업 대기열  (파일을 한 개씩 차례로 ffmpeg 에 넘김. 창이 멈추지 않도록 메인 루프에서 조금씩 확인)
;   상태는 모두 $g_oCtx 에 둡니다: Queue(대기 목록, "경로|경로|"), QTotal, CurPid, CurFile, CurOut, CurOutFile(결과 파일 목록 "경로|경로|"),
;                                   CurMode(seek / fps), CurJpg / CurPng(이번 실행의 결과 경로. 재시도용), DropList(드롭된 파일. 메인 루프가 비움),
;                                   CurStart(시작 시각 yyyymmddhhmmss), CurTimer, CntOk, CntSkip, CntFail, CntIgnore(동영상이 아니라 무시한 개수), FailNames
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _Queue_Init
; 대기열 상태를 비웁니다. (_Init_Context 에서 호출)
; -------------------------------------------------------------------------------------------------
Func _Queue_Init()
	$g_oCtx.Item("Queue") = ""
	$g_oCtx.Item("CurPid") = 0
	$g_oCtx.Item("CurFile") = ""
	$g_oCtx.Item("CurOut") = ""
	$g_oCtx.Item("CurOutFile") = ""
	$g_oCtx.Item("CurStart") = 0
	$g_oCtx.Item("CurTimer") = 0
	$g_oCtx.Item("CurMode") = ""
	$g_oCtx.Item("CurJpg") = ""
	$g_oCtx.Item("CurPng") = ""
	$g_oCtx.Item("CmdFiles") = ""
	$g_oCtx.Item("DropList") = ""
	_Queue_ResetCounters()
EndFunc   ;==>_Queue_Init

; -------------------------------------------------------------------------------------------------
; Function: _Queue_ResetCounters
; 새 묶음을 시작할 때 처리 개수를 0 으로 되돌림
; -------------------------------------------------------------------------------------------------
Func _Queue_ResetCounters()
	$g_oCtx.Item("QTotal") = 0
	$g_oCtx.Item("CntOk") = 0
	$g_oCtx.Item("CntSkip") = 0
	$g_oCtx.Item("CntFail") = 0
	$g_oCtx.Item("CntIgnore") = 0
	$g_oCtx.Item("FailNames") = ""
EndFunc   ;==>_Queue_ResetCounters

; -------------------------------------------------------------------------------------------------
; Function: _Queue_IsBusy
; 처리 중이거나 대기 중인 파일이 있으면 True
; -------------------------------------------------------------------------------------------------
Func _Queue_IsBusy()
	Return ($g_oCtx.Item("CurPid") <> 0 Or $g_oCtx.Item("Queue") <> "")
EndFunc   ;==>_Queue_IsBusy

; -------------------------------------------------------------------------------------------------
; Function: _IsMovieFile
; 확장자가 $MOVIE_EXTS 에 있으면 True (대소문자 무시)
; -------------------------------------------------------------------------------------------------
Func _IsMovieFile($sPath)
	Local $sExt = StringLower(StringRegExpReplace($sPath, $RE_FILEEXT, ""))
	Return (StringInStr($MOVIE_EXTS, "|" & $sExt & "|") > 0)
EndFunc   ;==>_IsMovieFile

; -------------------------------------------------------------------------------------------------
; Function: _Queue_AddFiles
; 파일 목록("경로|경로|...")을 대기열에 추가. 없는 파일 / 폴더는 건너뜀. 반환: 추가된 개수
;   $bFilter : True 면 동영상 확장자가 아닌 파일은 무시하고 CntIgnore 에 셈 (드롭 / 명령줄용).
;              False 면 거르지 않음 (Add Files 로 사용자가 직접 고른 파일용)
;   상대 경로는 현재 작업 폴더 기준 절대 경로로 바꿉니다. (ffmpeg 은 App\ffmpeg 폴더에서 실행되므로 상대 경로로는 파일을 못 찾음)
;   처리 중이 아닐 때 추가하면 새 묶음으로 보고 개수를 초기화합니다.
; -------------------------------------------------------------------------------------------------
Func _Queue_AddFiles($sList, $bFilter = True)
	If $sList = "" Then Return 0
	If Not _Queue_IsBusy() Then _Queue_ResetCounters()

	Local $aList = StringSplit($sList, $CMD_FILE_SEP, $STR_NOCOUNT)
	Local $iAdded = 0
	Local $i
	Local $sPath
	For $i = 0 To UBound($aList) - 1
		$sPath = $aList[$i]
		If $sPath = "" Then ContinueLoop
		If Not (StringInStr($sPath, ":") Or StringLeft($sPath, 2) = "\\") Then $sPath = _WinAPI_PathCanonicalize(@WorkingDir & "\" & $sPath)
		If Not FileExists($sPath) Then
			_Log("MSC", "[Input] File not found, skipped: " & $sPath, "WARN")
			ContinueLoop
		EndIf
		If StringInStr(FileGetAttrib($sPath), "D") Then
			_Log("MSC", "[Input] Folder is not supported, skipped: " & $sPath, "WARN")
			ContinueLoop
		EndIf
		If $bFilter And Not _IsMovieFile($sPath) Then
			$g_oCtx.Item("CntIgnore") = $g_oCtx.Item("CntIgnore") + 1
			_Log("MSC", "[Input] Not a movie file, ignored: " & $sPath, "DEBUG")
			ContinueLoop
		EndIf
		$g_oCtx.Item("Queue") = $g_oCtx.Item("Queue") & $sPath & $CMD_FILE_SEP
		$g_oCtx.Item("QTotal") = $g_oCtx.Item("QTotal") + 1
		$iAdded += 1
		_Log("MSC", "[Input] Queued: " & $sPath, "INFO")
	Next
	Return $iAdded
EndFunc   ;==>_Queue_AddFiles

; -------------------------------------------------------------------------------------------------
; Function: _Queue_Tick
; 메인 루프에서 반복 호출. 실행 중이면 확인하고, 아니면 다음 파일을 시작하고, 모두 끝나면 요약을 표시합니다.
; -------------------------------------------------------------------------------------------------
Func _Queue_Tick($idStatus)
	If $g_oCtx.Item("CurPid") <> 0 Then
		_Queue_Poll()
	ElseIf $g_oCtx.Item("Queue") <> "" Then
		_Queue_StartNext($idStatus)
	Else
		Return
	EndIf
	If Not _Queue_IsBusy() Then _Queue_Summary($idStatus)
EndFunc   ;==>_Queue_Tick

; -------------------------------------------------------------------------------------------------
; Function: _Queue_ShowStatus
; 상태 줄에 "Processing 2/5: 파일명" 표시
; -------------------------------------------------------------------------------------------------
Func _Queue_ShowStatus($idStatus, $sFile)
	Local $iDone = $g_oCtx.Item("CntOk") + $g_oCtx.Item("CntSkip") + $g_oCtx.Item("CntFail")
	GUICtrlSetColor($idStatus, $THEME_STATUS)
	GUICtrlSetData($idStatus, "Processing " & ($iDone + 1) & "/" & $g_oCtx.Item("QTotal") & ": " & StringRegExpReplace($sFile, $RE_FILENAME, ""))
EndFunc   ;==>_Queue_ShowStatus

; -------------------------------------------------------------------------------------------------
; Function: _Queue_StartNext
; 대기열의 첫 파일을 꺼내 ffmpeg 를 실행하고 처리 상태(CurPid 등)를 채웁니다.
;   결과 파일 목록 = OutputFormat 에 따른 jpg / png. "덮어쓰기 끔" 이면 이미 있는 형식은 만들지 않고,
;   만들 형식이 하나도 없으면 실행하지 않고 건너뜀으로 처리합니다.
; -------------------------------------------------------------------------------------------------
Func _Queue_StartNext($idStatus)
	Local $sQ = $g_oCtx.Item("Queue")
	Local $iPos = StringInStr($sQ, $CMD_FILE_SEP)
	Local $sFile = StringLeft($sQ, $iPos - 1)
	$g_oCtx.Item("Queue") = StringTrimLeft($sQ, $iPos)

	_Queue_ShowStatus($idStatus, $sFile)

	Local $sFmt = _Snap_Formats()
	Local $bOverwrite = ($g_oCtx.Item("General_Overwrite") = "1")
	Local $sJpgOut = ""
	Local $sPngOut = ""
	Local $sPath
	If $sFmt <> $FMT_PNG Then
		$sPath = _Snap_OutputPath($sFile, $FMT_JPG)
		If $bOverwrite Or Not FileExists($sPath) Then $sJpgOut = $sPath
	EndIf
	If $sFmt <> $FMT_JPG Then
		$sPath = _Snap_OutputPath($sFile, $FMT_PNG)
		If $bOverwrite Or Not FileExists($sPath) Then $sPngOut = $sPath
	EndIf

	; 덮어쓰기를 끈 상태에서 만들 파일이 하나도 없으면 ffmpeg 를 실행하지 않고 건너뜀
	If $sJpgOut = "" And $sPngOut = "" Then
		_Queue_Finish($sFile, $RES_SKIP, "Output already exists")
		Return
	EndIf

	Local $sExe = @ScriptDir & $FFMPEG_EXE_REL
	If Not FileExists($sExe) Then
		_Queue_Finish($sFile, $RES_FAIL, "ffmpeg.exe not found: " & $sExe & " Code: " & $ERR_LAUNCH_FAILED)
		Return
	EndIf

	; 저장 폴더가 지정되어 있고 없으면 만들어 둠
	Local $sSaveDir = _Snap_SaveDir()
	If $sSaveDir <> "" And Not FileExists($sSaveDir) Then DirCreate($sSaveDir)

	Local $iPid = _Queue_Launch($sFile, $sJpgOut, $sPngOut, False)
	Local $iSysErr = @extended
	If $iPid = 0 Then _Queue_Finish($sFile, $RES_FAIL, "Failed to execute ffmpeg. Code: " & $ERR_LAUNCH_FAILED & ", SysErr: " & $iSysErr)
EndFunc   ;==>_Queue_StartNext

; -------------------------------------------------------------------------------------------------
; Function: _Queue_Launch
; ffmpeg 를 실행하고 처리 상태(CurPid / CurFile / CurOutFile / CurStart 등)를 채웁니다. (처음 실행과 재시도에서 공통으로 사용)
;   반환: 프로세스 PID. 실행에 실패하면 0 (@error = 1, @extended = Run 의 오류 코드)
; -------------------------------------------------------------------------------------------------
Func _Queue_Launch($sFile, $sJpgOut, $sPngOut, $bForceFps)
	Local $sExe = @ScriptDir & $FFMPEG_EXE_REL
	Local $sCmd = _FFmpeg_BuildCmd($sExe, $sFile, $sJpgOut, $sPngOut, $bForceFps)
	_Log("MSC", "[Run] Mode: " & $g_oCtx.Item("CurMode"), "INFO")
	_Log("MSC", "[Run] " & $sCmd, "INFO")
	Local $iPid = Run($sCmd, @ScriptDir & $FFMPEG_DIR_REL, @SW_HIDE, BitOR($STDOUT_CHILD, $STDERR_CHILD))
	Local $iSysErr = @error
	If $iPid = 0 Then Return SetError(1, $iSysErr, 0)

	Local $sOuts = ""
	If $sJpgOut <> "" Then $sOuts &= $sJpgOut & $CMD_FILE_SEP
	If $sPngOut <> "" Then $sOuts &= $sPngOut & $CMD_FILE_SEP

	$g_oCtx.Item("CurPid") = $iPid
	$g_oCtx.Item("CurFile") = $sFile
	$g_oCtx.Item("CurOut") = ""
	$g_oCtx.Item("CurOutFile") = $sOuts
	$g_oCtx.Item("CurJpg") = $sJpgOut
	$g_oCtx.Item("CurPng") = $sPngOut
	$g_oCtx.Item("CurStart") = Number(@YEAR & @MON & @MDAY & @HOUR & @MIN & @SEC)
	$g_oCtx.Item("CurTimer") = TimerInit()
	Return $iPid
EndFunc   ;==>_Queue_Launch

; -------------------------------------------------------------------------------------------------
; Function: _Queue_ReadOutput
; ffmpeg 의 출력(표준 출력 / 오류)을 읽어 CurOut 에 모읍니다. (비워 주지 않으면 파이프가 가득 차 ffmpeg 이 멈출 수 있음)
; -------------------------------------------------------------------------------------------------
Func _Queue_ReadOutput($iPid)
	Local $sChunk
	While 1
		$sChunk = StdoutRead($iPid)
		If @error Or $sChunk = "" Then ExitLoop
		$g_oCtx.Item("CurOut") = $g_oCtx.Item("CurOut") & $sChunk
	WEnd
	While 1
		$sChunk = StderrRead($iPid)
		If @error Or $sChunk = "" Then ExitLoop
		$g_oCtx.Item("CurOut") = $g_oCtx.Item("CurOut") & $sChunk
	WEnd
EndFunc   ;==>_Queue_ReadOutput

; -------------------------------------------------------------------------------------------------
; Function: _Queue_Poll
; 실행 중인 ffmpeg 가 끝났는지 확인. 끝났으면 결과 파일로 성공 여부를 판정합니다.
;   성공 판정 = "만들기로 한 결과 파일이 모두 있고, 크기가 0 보다 크고, 이번 실행 시작 시각 이후에 만들어졌는가". (종료 코드는 로그용으로만 기록)
;   이전 실행의 결과 파일을 성공으로 오판하지 않기 위함입니다. (ffmpeg 은 실패해도 0 바이트 파일을 남길 수 있어 크기도 확인)
;   빠른 방식(seek)이 실패하면 자동으로 느린 방식(fps)으로 한 번 더 시도합니다.
; -------------------------------------------------------------------------------------------------
Func _Queue_Poll()
	Local $iPid = $g_oCtx.Item("CurPid")
	_Queue_ReadOutput($iPid)
	If ProcessExists($iPid) Then Return

	ProcessWaitClose($iPid)
	Local $iExit = @extended
	_Queue_ReadOutput($iPid)

	Local $sFile = $g_oCtx.Item("CurFile")
	Local $aOut = StringSplit($g_oCtx.Item("CurOutFile"), $CMD_FILE_SEP, $STR_NOCOUNT)
	Local $iRes = $RES_OK
	Local $sNote = ""
	Local $i

	Local $sOut = StringReplace(StringStripCR($g_oCtx.Item("CurOut")), @LF, " / ")
	_Log("MSC", "[Run] Exit code: " & $iExit & ", elapsed: " & Round(TimerDiff($g_oCtx.Item("CurTimer")) / 1000, 1) & " s", "DEBUG")
	_Log("MSC", "[Run] Output (last part): " & StringRight($sOut, $LOG_OUT_MAX), "DEBUG")

	For $i = 0 To UBound($aOut) - 1
		If $aOut[$i] = "" Then ContinueLoop
		If FileExists($aOut[$i]) Then
			_Log("MSC", "[Run] Output file: " & $aOut[$i] & ", size: " & FileGetSize($aOut[$i]) & ", modified: " & FileGetTime($aOut[$i], $FT_MODIFIED, $FT_STRING) & ", started: " & $g_oCtx.Item("CurStart"), "DEBUG")
			If Number(FileGetTime($aOut[$i], $FT_MODIFIED, $FT_STRING)) < $g_oCtx.Item("CurStart") Then $iRes = $RES_FAIL
			If FileGetSize($aOut[$i]) = 0 Then $iRes = $RES_FAIL
		Else
			_Log("MSC", "[Run] Output file not found: " & $aOut[$i], "DEBUG")
			$iRes = $RES_FAIL
		EndIf
		$sNote &= ($sNote = "" ? "" : ", ") & $aOut[$i]
	Next

	; 빠른 방식이 실패하면 느린 방식으로 재시도 (재시도가 실행되면 다음 확인으로 넘어감)
	If $iRes <> $RES_OK And $g_oCtx.Item("CurMode") = $MODE_SEEK Then
		_Log("MSC", "[Run] Seek mode failed. Retrying with full decode. Output: " & StringRight($sOut, $LOG_OUT_MAX), "WARN")
		If _Queue_Launch($sFile, $g_oCtx.Item("CurJpg"), $g_oCtx.Item("CurPng"), True) <> 0 Then Return
	EndIf

	$g_oCtx.Item("CurPid") = 0
	If $iRes = $RES_OK Then
		_Queue_Finish($sFile, $RES_OK, $sNote)
	Else
		_Queue_Finish($sFile, $RES_FAIL, "Output file was not created. Code: " & $ERR_GENERAL & ", ExitCode: " & $iExit)
	EndIf
EndFunc   ;==>_Queue_Poll

; -------------------------------------------------------------------------------------------------
; Function: _Queue_Finish
; 파일 하나의 결과를 기록 (개수 증가 + 로그). $sNote 는 로그에 남는 설명 (영어)
; -------------------------------------------------------------------------------------------------
Func _Queue_Finish($sFile, $iRes, $sNote)
	Switch $iRes
		Case $RES_OK
			$g_oCtx.Item("CntOk") = $g_oCtx.Item("CntOk") + 1
			_Log("MSC", "[Done] Created: " & $sNote, "INFO")
		Case $RES_SKIP
			$g_oCtx.Item("CntSkip") = $g_oCtx.Item("CntSkip") + 1
			_Log("MSC", "[Done] Skipped: " & $sFile & " (" & $sNote & ")", "INFO")
		Case Else
			$g_oCtx.Item("CntFail") = $g_oCtx.Item("CntFail") + 1
			$g_oCtx.Item("FailNames") = $g_oCtx.Item("FailNames") & StringRegExpReplace($sFile, $RE_FILENAME, "") & $CMD_FILE_SEP
			_Log("MSC", "[Error] Failed: " & $sFile & " - " & $sNote, "ERROR")
	EndSwitch
EndFunc   ;==>_Queue_Finish

; -------------------------------------------------------------------------------------------------
; Function: _Queue_Summary
; 모든 파일이 끝났을 때 상태 줄과 (설정에 따라) 완료 메시지 창에 결과를 표시
; -------------------------------------------------------------------------------------------------
Func _Queue_Summary($idStatus)
	Local $iOk = $g_oCtx.Item("CntOk")
	Local $iSkip = $g_oCtx.Item("CntSkip")
	Local $iFail = $g_oCtx.Item("CntFail")
	Local $sMsg = "Done: " & $iOk & " OK"
	If $iSkip > 0 Then $sMsg &= ", " & $iSkip & " skipped"
	If $iFail > 0 Then $sMsg &= ", " & $iFail & " failed"
	If $g_oCtx.Item("CntIgnore") > 0 Then $sMsg &= ", " & $g_oCtx.Item("CntIgnore") & " ignored"

	GUICtrlSetData($idStatus, $sMsg)
	GUICtrlSetColor($idStatus, ($iFail > 0 ? $THEME_WARN : $THEME_ACCENT))
	_Log("MSC", "[Done] " & $sMsg, "INFO")

	If $g_oCtx.Item("General_ShowMessage") <> "1" Then Return

	Local $iType = $MB_ICONINFORMATION
	If $iFail > 0 Then
		Local $aFail = StringSplit($g_oCtx.Item("FailNames"), $CMD_FILE_SEP, $STR_NOCOUNT)
		Local $iShow = UBound($aFail) - 1   ; 끝의 빈 항목 제외
		Local $i
		$iType = $MB_ICONWARNING
		$sMsg &= @CRLF & @CRLF & "Failed:"
		For $i = 0 To $iShow - 1
			If $i >= $SUMMARY_FAIL_MAX Then
				$sMsg &= @CRLF & "... and " & ($iShow - $SUMMARY_FAIL_MAX) & " more"
				ExitLoop
			EndIf
			$sMsg &= @CRLF & $aFail[$i]
		Next
	EndIf
	_MsgBoxSquare($iType, $g_oCtx.Item("ToolName"), $sMsg)
EndFunc   ;==>_Queue_Summary

; =================================================================================================
; [9] 사용자 정의 (Custom Functions)
;   MIIIME Snapshot Creator 의 화면과 시작 / 종료 준비를 담당합니다. (설정 항목 [2], ffmpeg 명령 [3], 작업 대기열 [4])
; =================================================================================================

; -------------------------------------------------------------------------------------------------
; Function: _Main_Tool
; 도구 본체. [0] 의 Step 6 에서 호출됩니다. 창을 닫으면 끝나고 _Safe_Exit_Routine 이 실행됩니다.
; -------------------------------------------------------------------------------------------------
Func _Main_Tool()
	_Log("CORE", "[Tool] Main started.", "INFO")
	_Custom_Register()
	_Gui_Main()
	_Log("CORE", "[Tool] Main finished.", "INFO")
EndFunc   ;==>_Main_Tool

; >>>>> [OPTIONAL: GUI] BEGIN  (GUI 가 없는 도구는 BEGIN ~ END 전체 삭제) >>>>>
; -------------------------------------------------------------------------------------------------
; Function: _Gui_Main
; 메인 창: 드롭 영역 + [Add Files] + [Settings] + 상태 줄.
;   이 창에는 Input 이 없어서 GUISetFont 를 써도 됩니다. (Label 에는 GUICtrlSetFont 금지)
;   exe 에 파일을 드롭하거나 명령줄로 넘긴 파일은 창이 뜬 직후 바로 처리합니다.
;   처리 중에는 [Settings] 를 막고, 창을 닫으면 확인 후 ffmpeg 를 중단합니다.
; -------------------------------------------------------------------------------------------------
Func _Gui_Main()
	Local $hGUI = GUICreate($g_oCtx.Item("ToolName"), $WIN_W, $WIN_H, -1, -1, -1, $WS_EX_ACCEPTFILES)
	GUISetFont(9, 400, 0, "", $hGUI)
	GUISetBkColor($THEME_BG, $hGUI)
	_ApplySquareCorners($hGUI)
	GUIRegisterMsg($WM_DROPFILES, "_WM_DROPFILES")   ; 여러 파일 드롭 (@GUI_DragFile 은 1개만 알려주므로 직접 받음)

	Local $idDrop = GUICtrlCreateLabel("Drop movie files here", $DROP_X, $DROP_Y, $DROP_W, $DROP_H, BitOR($SS_CENTER, $SS_CENTERIMAGE))
	GUICtrlSetColor($idDrop, $THEME_TEXT)
	GUICtrlSetBkColor($idDrop, $DROP_BG)

	Local $idAdd = GUICtrlCreateButton("Add Files", $BTN_ADD_X, $BTN_Y, $BTN_ADD_W, $BTN_H)
	_DisableTheme(GUICtrlGetHandle($idAdd))
	Local $idSet = GUICtrlCreateButton("Settings", $BTN_SET_X, $BTN_Y, $BTN_SET_W, $BTN_H)
	_DisableTheme(GUICtrlGetHandle($idSet))

	Local $idStatus = GUICtrlCreateLabel("Ready", $STATUS_X, $STATUS_Y, $STATUS_W, $STATUS_H)
	GUICtrlSetColor($idStatus, $THEME_STATUS)
	GUICtrlSetBkColor($idStatus, $THEME_BG)

	; 명령줄로 받은 파일을 대기열에 넣음 (컨트롤을 모두 만든 뒤)
	_Gui_AddMovies($g_oCtx.Item("CmdFiles"), $idStatus, True)

	GUISetState(@SW_SHOW, $hGUI)

	Local $iMsg
	Local $sSel
	Local $bBusy = False
	Local $bNow
	While 1
		$iMsg = GUIGetMsg()
		; 클릭을 받은 직후 눌린 표시를 해제 (파일 선택 창 / 설정 창이 열리기 전에 처리)
		; 입력칸이 없는 창이므로 포커스는 창 자체로 옮김 (창이 닫힌 뒤 버튼에 테두리가 되살아나지 않도록)
		Switch $iMsg
			Case $idAdd, $idSet
				DllCall("user32.dll", "hwnd", "SetFocus", "hwnd", $hGUI)
				_Btn_Release($idAdd, $MY_BS_PUSHBUTTON)
				_Btn_Release($idSet, $MY_BS_PUSHBUTTON)
		EndSwitch
		Switch $iMsg
			Case $GUI_EVENT_CLOSE
				If Not _Queue_IsBusy() Then ExitLoop
				If _MsgBoxYesNo($MB_ICONWARNING, $g_oCtx.Item("ToolName"), "Processing is in progress." & @CRLF & "Quit anyway?") = $IDYES Then ExitLoop

			Case $idAdd
				$sSel = FileOpenDialog($FILE_DIALOG_TITLE, "", $FILE_DIALOG_FILTER, BitOR($FD_FILEMUSTEXIST, $FD_MULTISELECT), "", $hGUI)
				If Not @error Then _Gui_AddMovies(_Dialog_ToList($sSel), $idStatus, False)   ; 직접 고른 파일은 거르지 않음

			Case $idSet
				_Gui_Settings($hGUI)
				; 설정 창이 닫히면 첫 버튼(Add Files)으로 포커스가 옮겨가므로, 창으로 되돌리고 버튼 표시를 해제
				DllCall("user32.dll", "hwnd", "SetFocus", "hwnd", $hGUI)
				_Btn_Release($idAdd, $MY_BS_PUSHBUTTON)
				_Btn_Release($idSet, $MY_BS_PUSHBUTTON)
		EndSwitch

		; 드롭된 파일 (_WM_DROPFILES 가 모아 둔 목록) 을 대기열에 추가
		If $g_oCtx.Item("DropList") <> "" Then
			$sSel = $g_oCtx.Item("DropList")
			$g_oCtx.Item("DropList") = ""
			_Log("MSC", "[Input] Dropped: " & $sSel, "DEBUG")
			_Gui_AddMovies($sSel, $idStatus, True)
		EndIf

		_Queue_Tick($idStatus)

		; 처리 중에는 Settings 를 막음 (바뀐 순간에만 상태 변경)
		$bNow = _Queue_IsBusy()
		If $bNow <> $bBusy Then
			$bBusy = $bNow
			GUICtrlSetState($idSet, ($bBusy ? $GUI_DISABLE : $GUI_ENABLE))
		EndIf

		Sleep($POLL_SLEEP_MS)
	WEnd
	GUIRegisterMsg($WM_DROPFILES, "")
	GUIDelete($hGUI)
EndFunc   ;==>_Gui_Main

; -------------------------------------------------------------------------------------------------
; Function: _WM_DROPFILES
; 창에 파일을 드롭했을 때 호출되는 메시지 처리기. 드롭된 모든 파일의 경로를 ctx "DropList" ("경로|경로|") 에 덧붙입니다.
;   여기서는 목록만 모으고, 대기열 추가는 메인 루프가 합니다. (메시지 처리기 안에서 오래 걸리는 작업을 하지 않기 위함)
;   0 을 돌려주어 AutoIt 기본 처리(@GUI_DragFile 1개)가 같이 실행되지 않게 합니다.
; -------------------------------------------------------------------------------------------------
Func _WM_DROPFILES($hWnd, $iMsg, $wParam, $lParam)
	#forceref $hWnd, $iMsg, $lParam
	Local $aRet = DllCall("shell32.dll", "uint", "DragQueryFileW", "handle", $wParam, "uint", $DRAGQUERY_COUNT, "ptr", 0, "uint", 0)
	If @error Then Return 0
	Local $iCount = $aRet[0]
	Local $sList = ""
	Local $i
	Local $iLen
	Local $tBuf
	For $i = 0 To $iCount - 1
		$aRet = DllCall("shell32.dll", "uint", "DragQueryFileW", "handle", $wParam, "uint", $i, "ptr", 0, "uint", 0)
		If @error Then ContinueLoop
		$iLen = $aRet[0]
		$tBuf = DllStructCreate("wchar[" & ($iLen + 1) & "]")
		DllCall("shell32.dll", "uint", "DragQueryFileW", "handle", $wParam, "uint", $i, "struct*", $tBuf, "uint", $iLen + 1)
		$sList &= DllStructGetData($tBuf, 1) & $CMD_FILE_SEP
	Next
	DllCall("shell32.dll", "none", "DragFinish", "handle", $wParam)
	$g_oCtx.Item("DropList") = $g_oCtx.Item("DropList") & $sList
	Return 0
EndFunc   ;==>_WM_DROPFILES

; -------------------------------------------------------------------------------------------------
; Function: _Gui_AddMovies
; 파일 목록을 대기열에 추가하고, 추가된 파일이 없고 무시된 파일만 있으면 상태 줄에 안내합니다.
;   $bFilter : _Queue_AddFiles 의 같은 인수 (True = 동영상이 아닌 파일 무시)
; -------------------------------------------------------------------------------------------------
Func _Gui_AddMovies($sList, $idStatus, $bFilter)
	Local $iAdded = _Queue_AddFiles($sList, $bFilter)
	If $iAdded > 0 Or _Queue_IsBusy() Or $g_oCtx.Item("CntIgnore") = 0 Then Return
	GUICtrlSetData($idStatus, "No movie files")
	GUICtrlSetColor($idStatus, $THEME_WARN)
EndFunc   ;==>_Gui_AddMovies

; -------------------------------------------------------------------------------------------------
; Function: _Dialog_ToList
; FileOpenDialog(다중 선택) 결과를 "전체경로|전체경로|" 목록으로 변환.
;   여러 개를 고르면 "폴더|파일1|파일2" 로 돌아오고, 한 개만 고르면 전체 경로 하나가 돌아옵니다.
; -------------------------------------------------------------------------------------------------
Func _Dialog_ToList($sSel)
	Local $aSel = StringSplit($sSel, $CMD_FILE_SEP, $STR_NOCOUNT)
	If UBound($aSel) < 2 Then Return $sSel
	Local $sDir = StringRegExpReplace($aSel[0], $RE_TRAIL_SLASH, "")
	Local $sList = ""
	Local $i
	For $i = 1 To UBound($aSel) - 1
		$sList &= $sDir & "\" & $aSel[$i] & $CMD_FILE_SEP
	Next
	Return $sList
EndFunc   ;==>_Dialog_ToList

; -------------------------------------------------------------------------------------------------
; Function: _Gui_Settings
; 설정 창: 쪽 버튼(General / Layout) + 설정 항목 표대로 만든 입력창 + Reset / OK / Cancel.
;   이 창에는 Input 이 있어서 GUISetFont 를 쓰지 않습니다. (Input 은 $ES_MULTILINE + _DisableTheme + _SetInputPadding)
;   OK 를 누르면 모든 값을 검사한 뒤 INI 에 저장하고 바로 적용합니다. 잘못된 값이 있으면 그 쪽으로 이동해 안내합니다.
;   창이 열려 있는 동안 메인 창은 비활성화합니다.
; -------------------------------------------------------------------------------------------------
Func _Gui_Settings($hParent)
	Local $aF = _Fields()
	Local $iCnt = UBound($aF)
	Local $aLbl[$iCnt]
	Local $aCtl[$iCnt]
	Local $aRow[$SET_PAGE_COUNT + 1]
	Local $aBtn[$SET_PAGE_COUNT + 1]
	Local $aBtnX = [0, $SET_PAGE_BTN_X1, $SET_PAGE_BTN_X2]
	Local $aTitle = StringSplit($SET_PAGE_TITLES, $FLD_SEP, $STR_NOCOUNT)
	Local $i
	Local $iPage
	Local $iY
	Local $sVal

	For $i = 0 To $SET_PAGE_COUNT
		$aRow[$i] = 0
		$aBtn[$i] = -1
	Next

	GUISetState(@SW_DISABLE, $hParent)
	Local $hGUI = GUICreate("Settings", $SET_W, $SET_H, -1, -1, BitOR($WS_CAPTION, $WS_POPUP), $WS_EX_TOPMOST, $hParent)
	GUISetBkColor($THEME_BG, $hGUI)
	_ApplySquareCorners($hGUI)

	; 쪽 버튼
	For $iPage = 1 To $SET_PAGE_COUNT
		$aBtn[$iPage] = GUICtrlCreateButton($aTitle[$iPage - 1], $aBtnX[$iPage], $SET_PAGE_BTN_Y, $SET_PAGE_BTN_W, $SET_PAGE_BTN_H)
		_DisableTheme(GUICtrlGetHandle($aBtn[$iPage]))
	Next

	; 설정 항목 표대로 이름 + 입력창(또는 체크박스) 생성
	For $i = 0 To $iCnt - 1
		$iPage = Number($aF[$i][$F_PAGE])
		$iY = $SET_ROW_Y0 + $aRow[$iPage] * $SET_ROW_PITCH
		$aRow[$iPage] += 1
		$sVal = $g_oCtx.Item(_Field_CtxKey($aF, $i))

		$aLbl[$i] = GUICtrlCreateLabel($aF[$i][$F_LABEL], $SET_LBL_X, $iY + $SET_LBL_DY, $SET_LBL_W, $SET_LBL_H)
		GUICtrlSetColor($aLbl[$i], $THEME_TEXT)
		GUICtrlSetBkColor($aLbl[$i], $THEME_BG)

		If $aF[$i][$F_TYPE] = $FT_BOOL Then
			$aCtl[$i] = GUICtrlCreateCheckbox("", $SET_CTL_X, $iY + $SET_CHK_DY, $SET_CHK_W, $SET_CHK_H)
			_DisableTheme(GUICtrlGetHandle($aCtl[$i]))
			GUICtrlSetBkColor($aCtl[$i], $THEME_BG)
			GUICtrlSetColor($aCtl[$i], $THEME_TEXT)
			If $sVal = "1" Then GUICtrlSetState($aCtl[$i], $GUI_CHECKED)
		Else
			$aCtl[$i] = GUICtrlCreateInput($sVal, $SET_CTL_X, $iY, $SET_CTL_W, $SET_CTL_H, BitOR($GUI_SS_DEFAULT_INPUT, $ES_MULTILINE))
			_DisableTheme(GUICtrlGetHandle($aCtl[$i]))
			_SetInputPadding(GUICtrlGetHandle($aCtl[$i]), $SET_CTL_W, $SET_CTL_H, $INPUT_PAD_TOP)
		EndIf
	Next

	Local $idHint = GUICtrlCreateLabel($SET_HINT, $SET_LBL_X, $SET_HINT_Y, $SET_HINT_W, $SET_HINT_H)
	GUICtrlSetColor($idHint, $THEME_STATUS)
	GUICtrlSetBkColor($idHint, $THEME_BG)

	Local $btnReset = GUICtrlCreateButton("Reset", $SET_BTN_RESET_X, $SET_BTN_Y, $SET_BTN_W, $SET_BTN_H)
	_DisableTheme(GUICtrlGetHandle($btnReset))
	Local $btnOk = GUICtrlCreateButton("OK", $SET_BTN_OK_X, $SET_BTN_Y, $SET_BTN_W, $SET_BTN_H)
	_DisableTheme(GUICtrlGetHandle($btnOk))
	Local $btnCancel = GUICtrlCreateButton("Cancel", $SET_BTN_CANCEL_X, $SET_BTN_Y, $SET_BTN_W, $SET_BTN_H)
	_DisableTheme(GUICtrlGetHandle($btnCancel))

	_Settings_ShowPage($aF, $aLbl, $aCtl, $aBtn, $aTitle, $idHint, 1)
	GUISetState(@SW_SHOW, $hGUI)

	; 눌린 표시를 해제할 버튼 목록 (쪽 버튼 + Reset / OK / Cancel)
	Local $aRel[$SET_PAGE_COUNT + 3]
	For $i = 1 To $SET_PAGE_COUNT
		$aRel[$i - 1] = $aBtn[$i]
	Next
	$aRel[$SET_PAGE_COUNT] = $btnReset
	$aRel[$SET_PAGE_COUNT + 1] = $btnOk
	$aRel[$SET_PAGE_COUNT + 2] = $btnCancel

	Local $iCurPage = 1
	_Settings_CursorEnd($aF, $aCtl, $iCurPage)   ; 처음 열 때 입력칸 전체 선택 방지

	Local $iMsg
	Local $iBad
	Local $p
	Local $bDone = False
	While Not $bDone
		$iMsg = GUIGetMsg()
		For $p = 1 To $SET_PAGE_COUNT
			If $iMsg = $aBtn[$p] Then
				$iCurPage = $p
				_Settings_ShowPage($aF, $aLbl, $aCtl, $aBtn, $aTitle, $idHint, $p)
				_Settings_CursorEnd($aF, $aCtl, $iCurPage)
				_Settings_ReleaseButtons($aRel)
			EndIf
		Next
		Switch $iMsg
			Case $btnCancel, $GUI_EVENT_CLOSE
				$bDone = True

			Case $btnReset
				_Settings_FillDefaults($aF, $aCtl)
				_Settings_CursorEnd($aF, $aCtl, $iCurPage)   ; 값을 바꾼 뒤에 커서를 끝에 둠
				_Settings_ReleaseButtons($aRel)

			Case $btnOk
				_Settings_CursorEnd($aF, $aCtl, $iCurPage)   ; 오류 메시지 창이 열리기 전에 해제
				_Settings_ReleaseButtons($aRel)
				$iBad = _Settings_Save($aF, $aCtl)
				If $iBad < 0 Then
					$bDone = True
				Else
					$iCurPage = Number($aF[$iBad][$F_PAGE])
					_Settings_ShowPage($aF, $aLbl, $aCtl, $aBtn, $aTitle, $idHint, $iCurPage)
					_Input_CursorEnd($aCtl[$iBad])   ; 잘못된 값이 있는 입력칸에 커서를 둠
				EndIf
		EndSwitch
	WEnd

	GUISetState(@SW_ENABLE, $hParent)   ; 창을 지우기 전에 부모를 먼저 활성화 (포커스가 엉뚱한 곳으로 가지 않도록)
	GUIDelete($hGUI)
	WinActivate($hParent)
EndFunc   ;==>_Gui_Settings

; -------------------------------------------------------------------------------------------------
; Function: _Settings_ShowPage
; 선택한 쪽의 항목만 보이게 하고, 현재 쪽 버튼 이름을 [ ] 로 표시
; -------------------------------------------------------------------------------------------------
Func _Settings_ShowPage(ByRef $aF, ByRef $aLbl, ByRef $aCtl, ByRef $aBtn, ByRef $aTitle, $idHint, $iPage)
	Local $i
	Local $iState
	GUICtrlSetData($idHint, ($iPage = 1 ? $SET_HINT : $SET_HINT_LAYOUT))
	For $i = 0 To UBound($aF) - 1
		$iState = $GUI_HIDE
		If Number($aF[$i][$F_PAGE]) = $iPage Then $iState = $GUI_SHOW
		GUICtrlSetState($aLbl[$i], $iState)
		GUICtrlSetState($aCtl[$i], $iState)
	Next
	For $i = 1 To $SET_PAGE_COUNT
		If $i = $iPage Then
			GUICtrlSetData($aBtn[$i], "[ " & $aTitle[$i - 1] & " ]")
		Else
			GUICtrlSetData($aBtn[$i], $aTitle[$i - 1])
		EndIf
	Next
EndFunc   ;==>_Settings_ShowPage

; -------------------------------------------------------------------------------------------------
; Function: _Settings_CursorEnd
; 해당 쪽의 첫 번째 입력칸(체크박스 제외)에 커서를 끝에 둠
; -------------------------------------------------------------------------------------------------
Func _Settings_CursorEnd(ByRef $aF, ByRef $aCtl, $iPage)
	Local $i
	For $i = 0 To UBound($aF) - 1
		If Number($aF[$i][$F_PAGE]) = $iPage And $aF[$i][$F_TYPE] <> $FT_BOOL Then
			_Input_CursorEnd($aCtl[$i])
			Return
		EndIf
	Next
EndFunc   ;==>_Settings_CursorEnd

; -------------------------------------------------------------------------------------------------
; Function: _Settings_ReleaseButtons
; 설정 창의 모든 버튼에서 눌린 표시를 해제
; -------------------------------------------------------------------------------------------------
Func _Settings_ReleaseButtons(ByRef $aIds)
	Local $i
	For $i = 0 To UBound($aIds) - 1
		_Btn_Release($aIds[$i], $MY_BS_PUSHBUTTON)
	Next
EndFunc   ;==>_Settings_ReleaseButtons

; -------------------------------------------------------------------------------------------------
; Function: _Settings_FillDefaults
; 설정 창의 모든 입력을 기본값으로 되돌림 (저장은 OK 를 눌러야 함)
; -------------------------------------------------------------------------------------------------
Func _Settings_FillDefaults(ByRef $aF, ByRef $aCtl)
	Local $i
	For $i = 0 To UBound($aF) - 1
		If $aF[$i][$F_TYPE] = $FT_BOOL Then
			GUICtrlSetState($aCtl[$i], ($aF[$i][$F_DEF] = "1" ? $GUI_CHECKED : $GUI_UNCHECKED))
		Else
			GUICtrlSetData($aCtl[$i], $aF[$i][$F_DEF])
		EndIf
	Next
EndFunc   ;==>_Settings_FillDefaults

; -------------------------------------------------------------------------------------------------
; Function: _Settings_Save
; 설정 창의 모든 값을 검사하고 문제가 없으면 INI 에 저장한 뒤 _Load_Settings 으로 바로 적용합니다.
;   반환: -1 = 저장 완료, 0 이상 = 잘못된 값이 있는 항목의 번호 (안내 메시지를 이미 표시함. 아무것도 저장하지 않음)
; -------------------------------------------------------------------------------------------------
Func _Settings_Save(ByRef $aF, ByRef $aCtl)
	Local $iCnt = UBound($aF)
	Local $aNew[$iCnt]
	Local $i
	Local $sRaw
	Local $sIni = $g_oCtx.Item("IniFile")

	For $i = 0 To $iCnt - 1
		If $aF[$i][$F_TYPE] = $FT_BOOL Then
			$sRaw = (GUICtrlRead($aCtl[$i]) = $GUI_CHECKED ? "1" : "0")
		Else
			$sRaw = GUICtrlRead($aCtl[$i])
		EndIf
		$aNew[$i] = _Field_Normalize($aF, $i, $sRaw, False)
		If @error Then
			_MsgBoxSquare($MB_ICONERROR, $g_oCtx.Item("ToolName"), "Invalid value: " & $aF[$i][$F_LABEL] & @CRLF & _Field_Hint($aF, $i))
			Return $i
		EndIf
	Next

	For $i = 0 To $iCnt - 1
		IniWrite($sIni, $aF[$i][$F_SEC], $aF[$i][$F_KEY], $aNew[$i])
	Next
	_Load_Settings()
	_Log("MSC", "[Settings] Saved to " & $sIni, "INFO")
	Return -1
EndFunc   ;==>_Settings_Save
; <<<<< [OPTIONAL: GUI] END <<<<<

; -------------------------------------------------------------------------------------------------
; Function: _Custom_Register
; 사용자 정의 (실행 전): App\ffmpeg\ffmpeg.exe 가 있는지 확인하고 없으면 안내합니다. (실행은 계속)
; -------------------------------------------------------------------------------------------------
Func _Custom_Register()
	Local $sExe = @ScriptDir & $FFMPEG_EXE_REL
	If FileExists($sExe) Then
		_Log("MSC", "[Custom] ffmpeg found: " & $sExe, "INFO")
	Else
		_Log("MSC", "[Custom] ffmpeg not found: " & $sExe & " Code: " & $ERR_LAUNCH_FAILED, "WARN")
		_MsgBoxSquare($MB_ICONWARNING, $g_oCtx.Item("ToolName"), "ffmpeg.exe was not found." & @CRLF & "Place it here:" & @CRLF & $sExe)
	EndIf
EndFunc   ;==>_Custom_Register

; -------------------------------------------------------------------------------------------------
; Function: _Custom_Unregister
; 사용자 정의 (종료 후): 실행 중인 ffmpeg 가 남아 있으면 종료합니다. (_Safe_Exit_Routine 에서 호출. 창 / 대기 금지)
; -------------------------------------------------------------------------------------------------
Func _Custom_Unregister()
	Local $iPid = $g_oCtx.Item("CurPid")
	If $iPid <> 0 Then
		ProcessClose($iPid)
		_Log("MSC", "[Custom] Running ffmpeg terminated. PID: " & $iPid, "WARN")
	EndIf
EndFunc   ;==>_Custom_Unregister
