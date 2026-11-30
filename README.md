# Soft-Decision Viterbi Channel Codec on FPGA (Nexys4 DDR)

K=3, R=1/2 컨볼루션 인코더와 Soft-decision 비터비 디코더를 Verilog로 구현하고, Nexys4 DDR 보드에서 **1비트 오류를 넣고 원래 입력을 복원하는 과정**을 7-segment로 보여주는 프로젝트입니다.

> SoC설계및실습 팀 프로젝트

<br>

## 목차
1. [개요](#1-개요)
2. [동작 방법](#2-동작-방법)
3. [Top Level Block Diagram](#3-top-level-block-diagram)
4. [모듈 설명](#4-모듈-설명)
5. [디코더 제어 FSM](#5-디코더-제어-fsm-viterbi_fsm)
6. [Data Path 예시](#6-data-path-예시-입력-110-오류-on)
7. [입력별 결과](#7-입력별-결과)
8. [FPGA I/O](#8-fpga-io-nexys4-ddr)
9. [빌드 방법](#9-빌드-방법-vivado)
10. [설계 사양 및 한계](#10-설계-사양-및-한계)

<br>

## 1. 개요

통신 채널에서는 잡음 때문에 비트가 바뀔 수 있습니다. 이 프로젝트는 보내기 전에 여분 비트를 붙이는 **컨볼루션 부호**와, 받은 값에서 가장 그럴듯한 원본을 찾는 **비터비 디코더**로 이 문제를 해결합니다.

```
 입력 3비트 ──▶ 컨볼루션 인코더 ──▶ 코드워드 6비트 ──▶ (SW15: 1비트 오류 삽입) ──▶ 비터비 디코더 ──▶ 복원 3비트
    110              R = 1/2             110101                 111101                 최적 경로 탐색          110
```

| 항목 | 내용 |
|---|---|
| 부호 | 컨볼루션 부호 K = 3, R = 1/2 (상태 4개) |
| 생성 다항식 | G0 = 111 (현재 ⊕ 이전 ⊕ 전전), G1 = 101 (현재 ⊕ 전전) |
| 입력 / 코드워드 | 3비트 → 6비트, **din[2](MSB)부터 부호화**, 시작 상태 00 |
| 오류 삽입 | SW15 = 1이면 인코더 출력 `out[3]` 반전 |
| 디코딩 | Soft-decision (LLR ±8), Register Exchange 방식 경로 기록 |
| 보드 | Digilent Nexys4 DDR (Artix-7), 100 MHz |

<br>

## 2. 동작 방법

| 순서 | 조작 | 7-segment 표시 |
|---|---|---|
| 1 | SW2~SW0으로 입력 3비트 설정, SW15로 오류 ON/OFF | – |
| 2 | **N17 (BTNC)** : 인코딩 | 코드워드 6비트 (오른쪽 6자리) |
| 3 | **M18 (BTNU)** : 경로 계산 시작 | `Process` |
| 4 | **M17 (BTNR)** : 결과 | 복원된 3비트 (오른쪽 3자리) |

- 오류를 넣어도 디코더가 최적 경로를 찾아 **원래 입력이 그대로 복원**됩니다. 오류 여부는 화면에 따로 표시하지 않습니다.
- 화면은 버튼마다 플래그를 토글하는 방식이라, M18이나 M17을 한 번 더 누르면 이전 화면으로 돌아갑니다. N17은 언제든 코드워드 화면으로 돌아갑니다.

<br>

## 3. Top Level Block Diagram

![Top Level Block Diagram](docs/top_block_diagram.png)

- **Control Path** : `viterbi_fsm`이 디코더 각 모듈의 동작 순서를 정합니다.
- **Data Path** : `conv_encoder → LLR 변환 → viterbi_bmu → viterbi_bm_sel → acs → viterbi_path → conv_Display`

<br>

## 4. 모듈 설명

```
.
├── conv_top.v          # Top 모듈 (전체 연결, LLR 변환, 비트 순서 정리)
├── button.v            # 버튼 동기화 + 1클럭 펄스
├── conv_encoder.v      # 컨볼루션 인코더 + 오류 삽입
├── viterbi_bmu.v       # Branch Metric Unit
├── viterbi_bm_sel.v    # 트렐리스 연결 / 예상 출력 / 벌점 선택
├── ACS.v               # Add-Compare-Select (module acs)
├── viterbi_path.v      # 경로 기록 (Register Exchange)
├── viterbi_FSM.v       # 디코더 제어 FSM (module viterbi_fsm)
├── Display.v           # 7-segment 표시 (module conv_Display)
└── docs/               # README 그림
```

| 모듈 | 역할 | 주요 입출력 |
|---|---|---|
| `button` | 버튼 입력을 2단 플립플롭으로 동기화하고, 눌린 순간 1클럭 펄스 생성 | `btn` → `pls` |
| `conv_encoder` | `sel` 펄스가 오는 순간 `din[2:0]`을 상태 00에서 MSB부터 부호화해 저장. `err_sw = 1`이면 `out[3]` 반전 | `din`, `sel`, `err_sw` → `out[5:0]` |
| LLR 변환 (`conv_top`) | `pair`번째 쌍을 꺼내 0 → +8, 1 → −8. pair 0 = `out[5:4]`, 위쪽 비트 = G0 → `llr0` | `out`, `pair` → `llr0`, `llr1` |
| `viterbi_bmu` | 예상 출력 00·01·10·11 각각과의 거리(벌점)를 계산. 비트 1개 차이 = 8. 다음 클럭에 `bm_valid` | `llr0/1`, `bm_en` → `bm00~bm11` |
| `viterbi_bm_sel` | 도착 상태 `ns`로 들어오는 두 길의 이전 상태, 예상 출력, 벌점, 입력 비트 선택 | `ns` → `prev_s0/1`, `bm_b0/1`, `dec_bit` |
| `acs` | 두 후보(이전 PM + 벌점)를 더하고 비교해 작은 쪽 선택 (동점이면 경로 0). PM을 old/new 두 벌로 두고 `commit_en`에 교체 | → `surv_sel`, `best_state`, `best_pm` |
| `viterbi_path` | 상태마다 복원 비트 기록을 두고, 살아남은 길의 기록을 복사한 뒤 `pair`번째 칸에 `dec_bit` 기록 | → `path_bits = path[best_state]` |
| `viterbi_fsm` | 디코딩 순서 제어 (아래 FSM 참고) | `start`, `bm_valid` → 각 제어 신호 |
| `conv_Display` | `show_proc`, `show_output` 플래그로 코드워드 / Process / 결과를 선택해 8자리 스캔 | → `seg[6:0]`, `digit[7:0]` |

**비트 순서** : `path_bits[k]`는 k번째로 처리한 쌍의 비트(= din[2-k])이므로, top에서 `dec_bits = {path_bits[0], path_bits[1], path_bits[2]}`로 순서를 맞춰 Display에 보냅니다.

<br>

## 5. 디코더 제어 FSM (`viterbi_fsm`)

![viterbi_fsm](docs/viterbi_fsm.png)

| 상태 | 출력 | 다음 상태 |
|---|---|---|
| IDLE | – | `start` → INIT |
| INIT | `path_init` (PM, 기록 초기화) | → BM_START |
| BM_START | `bm_en` | → BM_WAIT |
| BM_WAIT | – | `bm_valid` → ACS_CALC |
| ACS_CALC | `acs_en` | → PATH_UPDATE |
| PATH_UPDATE | `path_acs_en` | → STATE_NEXT |
| STATE_NEXT | `state_idx + 1` | `state_idx < 3` → ACS_CALC, `= 3` → COMMIT |
| COMMIT | `commit_en` | → PAIR_NEXT |
| PAIR_NEXT | `pair + 1`, `state_idx = 0` | `pair < 2` → BM_START, `= 2` → DONE |
| DONE | `done`, `fin_en` | `start` → INIT, `!start` → IDLE |

한 쌍당 약 16클럭, 3쌍 처리에 약 50클럭(0.5 µs)이 걸립니다.

<details>
<summary>화면 상태 (conv_Display)</summary>

![display state](docs/display_state.png)

</details>

<br>

## 6. Data Path 예시 (입력 110, 오류 ON)

코드워드 `110101`에서 `out[3]`이 뒤집혀 `111101`이 디코더로 들어갑니다.

| Pair | 받은 G0 G1 | llr0, llr1 | bm00, bm01, bm10, bm11 | PM[00], [01], [10], [11] | 최종 경로 (상태 : 기록) |
|---|---|---|---|---|---|
| INIT | – | – | – | 0, INF, INF, INF | – |
| 0 | 11 | −8, −8 | 16, 8, 8, 0 | 16, INF, 0, INF | 10 : 1 |
| 1 | 11 (원래 01) | −8, −8 | 16, 8, 8, 0 | 32, 8, 16, 8 | 11 : 1 1 |
| 2 | 01 | +8, −8 | 8, 0, 16, 8 | 16, 8, 16, 16 | 01 : 1 1 0 |

최종 `best_state = 01`, `best_pm = 8` (1비트 정정) → 기록 1, 1, 0 = din[2], din[1], din[0] → **110 복원**

<br>

## 7. 입력별 결과

시뮬레이션으로 16가지 경우를 모두 확인했습니다.

| din | 오류 OFF 코드워드 | 결과 | 오류 ON 코드워드 | best_pm | 결과 |
|---|---|---|---|---|---|
| 000 | 000000 | 000 | 001000 | 8 | 000 |
| 001 | 000011 | 001 | 001011 | 8 | 001 |
| 010 | 001110 | 010 | 000110 | 8 | 010 |
| 011 | 001101 | 011 | 000101 | 8 | 011 |
| 100 | 111011 | 100 | 110011 | 8 | 100 |
| 101 | 111000 | 101 | 110000 | 8 | 101 |
| 110 | 110101 | 110 | 111101 | 8 | 110 |
| 111 | 110110 | 111 | 111110 | 8 | 111 |

<br>

## 8. FPGA I/O (Nexys4 DDR)

| Top 포트 | 보드 | 핀 | 동작 |
|---|---|---|---|
| `clk` | 100 MHz 오실레이터 | E3 | 시스템 클럭 |
| `reset` | CPU_RESETN | C12 | 전체 초기화 (active-low) |
| `sel` | BTNC | N17 | 인코딩 |
| `bm_btn` | BTNU | M18 | 경로 계산 시작 + Process 표시 |
| `out_btn` | BTNR | M17 | 결과 표시 |
| `din[0]`, `din[1]`, `din[2]` | SW0, SW1, SW2 | J15, L16, M13 | 입력 3비트 (SW2 = MSB) |
| `err_sw` | SW15 | V10 | 1비트 오류 삽입 |
| `seg[6:0]` | CA ~ CG | T10, R10, K16, K13, P15, T11, L18 | `seg[6]` = CA … `seg[0]` = CG (active-low) |
| `digit[7:0]` | AN0 ~ AN7 | J17, J18, T9, J14, P14, T14, K2, U13 | `digit[0]` = 맨 오른쪽 (active-low) |

<details>
<summary>XDC 예시</summary>

```tcl
set_property -dict { PACKAGE_PIN E3  IOSTANDARD LVCMOS33 } [get_ports { clk }]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { clk }]
set_property -dict { PACKAGE_PIN C12 IOSTANDARD LVCMOS33 } [get_ports { reset }]

set_property -dict { PACKAGE_PIN N17 IOSTANDARD LVCMOS33 } [get_ports { sel }]
set_property -dict { PACKAGE_PIN M18 IOSTANDARD LVCMOS33 } [get_ports { bm_btn }]
set_property -dict { PACKAGE_PIN M17 IOSTANDARD LVCMOS33 } [get_ports { out_btn }]

set_property -dict { PACKAGE_PIN J15 IOSTANDARD LVCMOS33 } [get_ports { din[0] }]
set_property -dict { PACKAGE_PIN L16 IOSTANDARD LVCMOS33 } [get_ports { din[1] }]
set_property -dict { PACKAGE_PIN M13 IOSTANDARD LVCMOS33 } [get_ports { din[2] }]
set_property -dict { PACKAGE_PIN V10 IOSTANDARD LVCMOS33 } [get_ports { err_sw }]

set_property -dict { PACKAGE_PIN T10 IOSTANDARD LVCMOS33 } [get_ports { seg[6] }]
set_property -dict { PACKAGE_PIN R10 IOSTANDARD LVCMOS33 } [get_ports { seg[5] }]
set_property -dict { PACKAGE_PIN K16 IOSTANDARD LVCMOS33 } [get_ports { seg[4] }]
set_property -dict { PACKAGE_PIN K13 IOSTANDARD LVCMOS33 } [get_ports { seg[3] }]
set_property -dict { PACKAGE_PIN P15 IOSTANDARD LVCMOS33 } [get_ports { seg[2] }]
set_property -dict { PACKAGE_PIN T11 IOSTANDARD LVCMOS33 } [get_ports { seg[1] }]
set_property -dict { PACKAGE_PIN L18 IOSTANDARD LVCMOS33 } [get_ports { seg[0] }]

set_property -dict { PACKAGE_PIN J17 IOSTANDARD LVCMOS33 } [get_ports { digit[0] }]
set_property -dict { PACKAGE_PIN J18 IOSTANDARD LVCMOS33 } [get_ports { digit[1] }]
set_property -dict { PACKAGE_PIN T9  IOSTANDARD LVCMOS33 } [get_ports { digit[2] }]
set_property -dict { PACKAGE_PIN J14 IOSTANDARD LVCMOS33 } [get_ports { digit[3] }]
set_property -dict { PACKAGE_PIN P14 IOSTANDARD LVCMOS33 } [get_ports { digit[4] }]
set_property -dict { PACKAGE_PIN T14 IOSTANDARD LVCMOS33 } [get_ports { digit[5] }]
set_property -dict { PACKAGE_PIN K2  IOSTANDARD LVCMOS33 } [get_ports { digit[6] }]
set_property -dict { PACKAGE_PIN U13 IOSTANDARD LVCMOS33 } [get_ports { digit[7] }]
```

</details>

<br>

## 9. 빌드 방법 (Vivado)

1. Vivado에서 새 RTL 프로젝트를 만들고 보드(또는 파트 `xc7a100tcsg324-1`)를 Nexys4 DDR로 선택합니다.
2. `*.v` 파일 9개를 Design Sources로 추가하고 Top을 `conv_top`으로 지정합니다.
3. 위 XDC를 Constraints로 추가합니다.
4. Synthesis → Implementation → Generate Bitstream 후 Hardware Manager로 보드에 프로그램합니다.

<br>

## 10. 설계 사양 및 한계

| 파라미터 | 값 |
|---|---|
| `N`, `FRAME_BITS` | 3 (입력 비트 수 = 처리할 쌍 수) |
| `K` | 3 (상태 4개) |
| `LLR_W` / `BM_W` / `PM_W` | 5 / 6 / 8 비트 |
| INF | 255 (도달할 수 없는 상태) |

- **꼬리 비트(tail bits)가 없습니다.** 시간상 마지막 쌍(`out[1:0]`)에 생긴 오류는 8개 입력 중 4개만 정정됩니다. 그래서 8개 입력 모두 정정되는 `out[3]`(가운데 쌍)을 오류 위치로 사용했습니다.
- 정정 가능한 오류는 1비트이며, LLR 크기를 ±8로 고정했기 때문에 결과는 Hard-decision과 같습니다. 구조는 LLR 크기가 다양한 실제 Soft-decision 입력으로 확장할 수 있습니다.
