========================================================================
             MIIIME Snapshot Creator (MSC™)
========================================================================

A tool that creates a snapshot contact sheet (JPG / PNG) from movie files.
It splits the movie length evenly into a Columns x Rows grid and captures each cell with ffmpeg.
Suitable for short video clips of 10 seconds or less (10 seconds or less).

동영상으로 스냅샷 시트(JPG / PNG)를 만드는 도구입니다. 
영상 길이를 가로 x 세로 칸으로 균등 분할하여 ffmpeg로 각 칸을 추출합니다.
10초 이하의 짧은 영상 클립에 적합합니다 (ComfyUI AI 영상 테스트 등).

========================================================================
[Features]
========================================================================

1. Snapshot Sheet
   - Splits the movie length evenly by Columns x Rows and builds one sheet.
   - Saves as JPG, PNG, or both from a single run.
   - Sets the sheet width, background color, and whether the first snapshot is the first frame.
   - Optional timestamp on each cell (00:00:01.25; font, size, color, alignment, shadow / outline).
   - Header and info text are not supported.

  [스냅샷 시트]
   - 영상 길이를 가로 x 세로 칸으로 균등 분할하여 시트 1장을 생성함.
   - JPG, PNG, 또는 한 번의 실행으로 둘 다 저장 가능.
   - 시트 너비, 배경색, 첫 그림을 첫 프레임으로 할지 설정 가능.
   - 칸마다 타임스탬프(00:00:01.25) 표시 선택 가능 (글꼴, 크기, 색상, 정렬, 그림자 / 테두리).
   - 헤더, 정보 글자는 지원하지 않음.

2. Batch Processing
   - Drag and drop multiple movies, or use [Add Files], to process them in order.
   - Files that are not movies are ignored on drop and command line.

  [일괄 처리]
   - 여러 동영상을 드래그 앤 드롭하거나 [Add Files]로 추가하면 차례로 처리함.
   - 드롭 / 명령줄로 들어온 동영상이 아닌 파일은 무시함.

3. Processing Modes
   - Snapshot times (length D, N cells): FirstFrame=0 -> (k + 0.5) x D / N,  FirstFrame=1 -> k x D / N.
   - Seek mode: jumps to each snapshot time and reads one frame only, so it is fast on long movies.
     Used when D >= SeekMinDuration and cells <= 36.
   - Full decode mode: decodes the whole movie. Used for short movies, more than 36 cells,
     or when seek mode fails (automatic retry).

  [처리 방식]
   - 촬영 시각 (영상 길이 D, 칸 수 N): FirstFrame=0 -> (k + 0.5) x D / N,  FirstFrame=1 -> k x D / N.
   - 빠른 방식 (seek): 각 시각으로 이동해 1프레임만 읽으므로 긴 영상에서 빠름.
     영상 길이 D >= SeekMinDuration 이고 칸 수 36 이하일 때 사용.
   - 전체 디코딩 방식: 영상 전체를 디코딩함. 짧은 영상, 칸 수 36 초과, 빠른 방식 실패 시(자동 재시도) 사용.

========================================================================
[Usage]
========================================================================

1. Drag movie files into the window, or click [Add Files].
2. Click [Settings] to change options. (Disabled while processing)
3. The sheet is saved next to the movie as "name + OutputSuffix", or in SavePath if set.

1. 동영상 파일을 창으로 드래그하거나 [Add Files]를 클릭.
2. 옵션 변경은 [Settings]를 클릭. (처리 중에는 비활성)
3. 시트는 동영상과 같은 위치에 "이름 + OutputSuffix"로 저장. SavePath 가 있으면 그 폴더에 저장.

Command-line arguments / 실행 인수
   <files> : 	Movie files to process right after launch.
              	실행 직후 바로 처리할 동영상 파일.
   --debug : 	Force LogLevel 1 (record everything) regardless of the INI value.
                 	INI 의 LogLevel 과 상관없이 로그를 전체 기록 (1단계).

========================================================================
[Configuration]
========================================================================

1. Setup
   - Download [ffmpeg] and place ffmpeg.exe in the App/ffmpeg/ path. (ffprobe is not needed)
   - [ffmpeg]를 다운받아 ffmpeg.exe 를 App/ffmpeg/ 경로에 배치. (ffprobe 불필요)

2. File Placement
   Place the optional .ini in the same directory as the executable.
   If the .ini is missing, default values are used.
   .ini는 실행 파일과 동일한 디렉토리에 배치. .ini 가 없으면 기본값으로 동작.
   If the .ini is missing and App/RawDat/MIIIMESnapshotCreator.ini exists, it is copied and used.
   .ini 가 없고 App/RawDat/ 에 같은 이름의 .ini 가 있으면 복사해서 사용.

3. Key INI Options (MIIIMESnapshotCreator.ini)

   [Options]
   LogLevel : 0=Off  1=DEBUG+(All)  2=INFO+  3=WARN+  4=ERROR only. Default: 0

   [General]
   SavePath       : Save folder. Empty = same folder as the movie. Default: (empty)
   OutputFormat   : jpg, png, or all (both). Default: jpg
   OutputSuffix   : Suffix after the movie name, without extension. Empty = same name as the movie. Default: (empty)
   JpgQuality     : 1-100 (higher = better quality). Default: 90
   PngCompression : 0-9 (higher = smaller file, slower). Default: 6
   Overwrite      : 1 = overwrite, 0 = skip existing output. Default: 1
   ShowMessage    : 1 = show result message after processing. Default: 1

   [Layout]
   Columns    : Number of columns (1-20). Default: 4
   Rows       : Number of rows (1-100). Default: 1
   Width      : Total sheet width in pixels. Default: 3000
   FirstFrame : 1 = first snapshot is the first frame (0 sec). Default: 0
   BgColor    : Background color RRGGBB. Empty = 000000. Default: (empty)
   TimeStamp  : font.ttf|size|color|align(l/c/r)|effect(s/o). Empty = off. Default: (empty)
                e.g. consola.ttf|28|FFFFFF|r|s

   [Advanced]
   LogRotationSize : Maximum log size in bytes. Rotates to .log.old when exceeded. Default: 5242880
   RetryLimit      : Retry count for file delete / move. Default: 10
   RetryDelay      : Retry interval in ms. Default: 50
   SeekMinDuration : Movies shorter than this (sec) use full decode. 0 = always seek mode. Default: 120

4. Directory Structure (상세 폴더 구조)

   MIIIMESnapshotCreator/
      ├─ MIIIMESnapshotCreator.exe      # Executable / 실행 파일
      ├─ MIIIMESnapshotCreator.ini      # Configuration file (optional) / 설정 파일 (선택)
      ├─ MIIIMESnapshotCreator.log      # Runtime log / 로그 파일 (LogLevel 1~4 일 때 생성)
      └─ App/
          ├─ ffmpeg/                    # ffmpeg.exe / 프로그램 폴더
          └─ RawDat/                    # Backup .ini (optional) / 원본 설정 파일 (선택)

______________________________________________________________________________________________________________________

This program was created with AutoIt. Some antivirus programs may incorrectly detect it as a virus.
본 프로그램은 AutoIt으로 제작되었습니다. 일부 백신이 바이러스로 오진 할 수 있습니다.

========================================================================
[Disclaimer]
========================================================================

Provided "AS IS", without warranty.
This is a private project. No technical support is provided.
본 프로그램은 "있는 그대로" 제공되며, 사용 중 발생하는 문제에 대해 제작자는 책임을 지지 않습니다.
기술 지원은 제공되지 않습니다.

Developer	: MIIIME 
Website		: https://www.miiime.com 
GitHub		: @miiimeworks 
Update		: 2026.12.21
