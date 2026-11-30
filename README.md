# Music Subscription Churn Analysis

KKBox 음악 스트리밍 구독 데이터(Kaggle)를 PostgreSQL과 SQL 중심으로 분석하여, 구독 이탈을 직접 정의하고 코호트 리텐션과 이탈 요인을 살펴본 프로젝트입니다.

---

## 1. Project Objective

본 프로젝트는 구독형 서비스의 거래 로그에서 **이탈을 SQL로 직접 정의**하고, 가입 시기별 코호트의 유지율과 이탈 요인을 분석하는 것을 목표로 합니다.

- 거래 데이터 정제 (중복, 파일 간 겹침, 취소 거래)
- 이탈 정의 설계 (30일 유예 기준 구독 구간, 윈도우 함수 활용)
- 첫 이용 월 기준 코호트 리텐션 분석
- 첫 구독 유형(무료 / 유료)에 따른 유지율·생존곡선 비교
- 첫 구독 시점의 특성(자동갱신, 상품 길이, 결제수단, 가입 경로)별 첫 갱신 이탈률 비교

분석과 집계는 SQL로 수행하고, Python은 DB 조회와 시각화에만 사용했습니다.

---

## 2. Dataset

- Source: Kaggle - WSDM KKBox's Churn Prediction Challenge
  - https://www.kaggle.com/competitions/kkbox-churn-prediction-challenge
- Platform: KKBox (음악 스트리밍 구독 서비스)
- Time Period: 2015-01-01 ~ 2017-03-31 (거래 기준)
- Sampling: 사용자(`msno`)의 **약 5%** 를 해시(`crc32(msno) % 20 == 0`)로 추출

### 사용한 파일

| 파일 | 내용 | 샘플 행 수 |
|---|---|---|
| members_v3 | 회원 정보 (city, bd, gender, registered_via, registration_init_time) | 338,193 |
| transactions | 구독 거래 내역 (2017-02-28까지) | 1,075,399 |
| transactions_v2 | 구독 거래 내역 (2017-03-31까지) | 71,538 |
| train_v2 | 이탈 라벨 (정의 검증용) | 48,429 |

- 일별 청취 로그(user_logs, 약 29GB)는 용량 문제로 사용하지 않았습니다. 이탈과 코호트 분석은 구독 거래만으로 수행했습니다.
- 해시 기준 샘플링이라 같은 사용자는 모든 파일에서 함께 추출되어 JOIN이 유지됩니다.
- 라벨(train_v2) 사용자만 뽑지 않고 전체 사용자를 샘플링한 이유는, 라벨 사용자만 쓰면 오래전에 떠난 사용자가 빠져 코호트 유지율이 실제보다 높게 나오기 때문입니다.

### 데이터 처리 메모

| 단계 | 행 수 | 비고 |
|---|---|---|
| transactions + transactions_v2 | 1,146,937 | 두 파일에 완전히 같은 행은 없음 |
| 완전 중복 행 제거 → transactions_all | 1,146,782 | 중복 155행 (transactions 내부) |
| 취소 행(is_cancel = 1) 제외 → sub_events | 1,102,068 | 취소 44,714행 제외 |

- transactions_v2는 3월 거래가 약 75%이고, 나머지는 2015~2017년 2월의 과거 거래입니다. transactions와 같은 날짜의 거래 쌍이 있었지만 만료일이 모두 달라 정정이 아닌 별개의 거래(체험 후 유료 구매, 플랜 변경 등)로 판단하여 그대로 합쳤습니다.
- `payment_plan_days`와 `plan_list_price`가 0인 거래가 약 4% 있으나 `actual_amount_paid`가 정상 금액인 실제 결제 거래입니다. 이용 기간은 이 컬럼이 아닌 `membership_expire_date`로 판단했습니다.
- 결제 금액이 0원인 거래는 무료 이용 기간으로 보고 이용에 포함하되, 첫 거래가 0원이면 무료 시작(`free_first`)으로 구분했습니다.
- 취소 거래는 플랜 변경일 수 있어 이용 기간 계산에서 제외했고, 취소 자체를 이탈로 보지 않았습니다.
- 취소 행만 있는 사용자 851명은 이용 구간이 없어 분석에서 제외했습니다.
- 라벨 사용자 48,429명 중 members에 정보가 있는 사용자는 42,923명(88.6%)입니다. 코호트는 가입일이 아닌 **첫 이용 월**로 만들었습니다.

---

## 3. Methodology

1. 샘플링 (`src/sample_data.py`): 압축을 풀지 않고 7z 스트림으로 읽어 사용자 5% 추출
2. PostgreSQL 적재 (`sql/01_schema.sql`, `sql/02_load.sql`)
3. 거래 통합·중복 제거 (`sql/03_build_transactions_all.sql`)
4. 이탈 정의 및 구독 구간 생성 (`sql/04_build_spells.sql`)
   - 취소 행 제외
   - 사용자별 정렬 후 직전까지의 최대 만료일 + 30일 안에 이어지는 거래는 같은 이용 구간으로 묶음 (갭 앤 아일랜드, 윈도우 함수)
   - 구간 상태: 다음 구간이 있으면 `churned_returned`, 마지막 구간이고 만료일 + 30일이 데이터 끝(2017-03-31) 이전이면 `churned_gone`, 그 외는 `censored`
5. 코호트 리텐션 (`sql/05_build_cohort.sql`)
   - 코호트: 첫 이용 월
   - 월별 이용 여부: 그 달에 이용 기간이 걸쳐 있으면 활성. 떠났다가 복귀한 사용자는 다시 활성으로 집계됩니다.
   - 2015년은 기존 가입자가 섞이므로 준비 기간으로 두고, 2016-01 이후 코호트를 분석
6. 첫 구독 유형별 코호트 분리 (`sql/06_cohort_by_entry_type.sql`): 첫 이용일의 결제 금액이 모두 0원이면 `free_first`, 아니면 `paid_first`
7. 이탈 요인 분석 (`sql/07_churn_analysis.sql`)
   - 지표: 첫 구독 상품 만료 후 30일 안에 재구독하지 않은 비율(첫 갱신 이탈)
   - 첫 상품 만료일 + 30일이 데이터 끝 이전인 사용자만 이탈 여부를 확정해 포함
   - 요인 비교는 유료로 시작한 사용자 대상
8. 시각화 (`src/viz_cohort.py`, `src/viz_churn.py`): 히트맵, 코호트 크기 vs M1, Kaplan-Meier 생존곡선(직접 구현), 요인별 이탈률
9. 정의 검증 (`sql/checks/`): train_v2 라벨과 대조, 중복·이상치 점검

---

## 4. Results

### 4.1 구독 구간

| 상태 | 구간 수 | 비중 |
|---|---|---|
| censored | 61,908 | 41.2% |
| churned_gone | 58,777 | 39.1% |
| churned_returned | 29,662 | 19.7% |

총 150,347개 구간(사용자 120,685명). 사용자 기준으로는 구간이 1개인 사용자가 97,278명, 2개 이상이 23,407명(19.4%)입니다.

### 4.2 코호트 리텐션 (첫 이용 월 기준, 2016-01 이후)

![Cohort Retention Heatmap](figures/cohort_retention_heatmap.png)

- 안정적인 코호트(2016-01 ~ 2016-06)의 3개월 유지율(M3)은 60~70%입니다.
- 2016-09 ~ 2016-11 코호트는 M3가 각각 41%, 30%, 21%로 크게 낮았습니다. 같은 기간 코호트 크기가 커졌습니다.

![Cohort Size vs M1](figures/cohort_size_vs_m1.png)

### 4.3 첫 구독 유형별 코호트

| 구분 | M3 유지율 | 비고 |
|---|---|---|
| paid_first (유료 시작) | 79.7 ~ 88.2% | 모든 코호트에서 안정적, 2016-09~11도 84~88% |
| free_first (무료 시작) | 4.2 ~ 14.4% | 2016-12(152명)는 22.4%로 소규모라 제외 |

무료 시작 사용자의 비중은 2016-01 19.8%, 2016-09 56.1%, 2016-10 69.0%, 2016-11 79.5%로 늘었다가 2016-12에 7.3%로 줄었습니다.

### 4.4 첫 구독 구간 생존곡선

![Survival by Entry Type](figures/survival_by_entry_type.png)

- 유료 시작(n = 29,667): 30일 전후에 첫 하락이 있고, 1년 시점 생존율은 약 65%입니다.
- 무료 시작(n = 17,753): 체험 만료 시점(약 5~7일)과 30일 전후에 급락하여 1년 시점 생존율은 약 3%입니다.

### 4.5 첫 갱신 이탈률

![Churn by Entry Type](figures/churn_by_entry_type.png)

| 진입 유형 | 사용자 수 | 첫 갱신 이탈률 |
|---|---|---|
| free_first | 17,595 | 92.9% |
| paid_first | 24,691 | 17.4% |

### 4.6 요인별 첫 갱신 이탈률 (유료 시작 사용자)

![Churn by Factor](figures/churn_by_factor.png)

| 요인 | 구분 | 사용자 수 | 이탈률 |
|---|---|---|---|
| 자동갱신 | 사용 | 16,557 | 8.2% |
| 자동갱신 | 미사용 | 8,134 | 36.1% |
| 첫 상품 길이 | 8~31일 | 21,048 | 15.0% |
| 첫 상품 길이 | 32일 이상 | 3,559 | 30.6% |
| 결제수단 | 41번 | 13,584 | 6.7% |
| 결제수단 | 38번 | 4,299 | 36.6% |
| 가입 경로 | 7번 | 10,403 | 5.7% |
| 가입 경로 | 3·4·9번 | 2,711 / 4,180 / 3,630 | 28.4 ~ 30.6% |

---

## 5. Key Findings

- 구독 이탈의 가장 큰 구분선은 첫 구독이 무료인지 여부였다. 무료 체험으로 시작한 사용자의 첫 갱신 이탈률은 92.9%(유료 전환 약 7%)이고, 유료로 시작한 사용자는 17.4%였다.
- 2016년 9~11월 코호트의 유지율 하락은 이탈 행동이 나빠졌다기보다 무료 시작 사용자의 비중이 급증한 구성 효과로 보인다. 같은 기간 유료 시작 사용자의 M3 유지율은 84~88%로 유지되었다. 무료 유입이 프로모션 때문이었는지는 데이터로 확인하지 못했다.
- 유료로 시작한 사용자는 1년 시점에도 약 65%가 첫 구독 구간에 남아 있었다.
- 자동갱신을 쓰는 사용자의 첫 갱신 이탈률(8.2%)은 쓰지 않는 사용자(36.1%)의 약 4분의 1이었다.
- 결제수단 41번과 가입 경로 7번이 이탈률이 낮은 구성에 많았다. 다만 이 요인들은 자동갱신과 서로 얽혀 있을 가능성이 커서 개별 효과로 해석하지 않았다.
- 성별(여성 26.3%, 남성 25.8%)과 연령대(24 ~ 29%) 사이의 차이는 작았다.
- 유지율을 "그 달에 이용 중인가"로 정의했기 때문에 M3보다 M6가 높아지는 코호트가 있다. 떠났다가 돌아온 사용자가 다시 집계되기 때문이다.

---

## 6. Limitations

- 사용자 5% 샘플이므로 절대 수치보다 비율과 패턴 중심으로 해석해야 합니다.
- 데이터가 2015-01-01에 시작해 2015년 코호트에는 기존 가입자가 섞여 분석에서 제외했습니다.
- 데이터가 2017-03-31에 끝나 이탈 여부를 확정할 수 없는 사용자가 있습니다. 요인 분석은 첫 상품 만료일 + 30일이 데이터 끝 이전인 사용자만 대상으로 해서, 유료 시작 사용자 29,667명 중 24,691명(83%)만 포함되었고 긴 상품이나 최근 가입자가 상대적으로 적게 포함되었습니다. 상품 길이 비교는 이 영향을 받을 수 있습니다.
- 생존곡선에서 데이터 끝 시점에 만료 후 유예 기간에 있는 사용자는 만료일에서 관측 중단(censored)으로 처리했습니다. 실제로는 이미 이용을 멈춘 사용자라서 곡선이 약간 높게 나올 수 있습니다.
- 이탈 정의는 30일 유예, 취소 거래 제외, 같은 날 거래의 병합 방식에 의존합니다. train_v2 라벨과의 대조는 방향이 일치하는지(갱신이 확인된 사용자의 라벨 이탈률이 2~6%, 3월에 끝난 사용자는 약 70%) 정도만 확인했고, 정확히 일치하는지는 검증하지 못했습니다. 이는 데이터가 3월 31일에 끝나 4월 갱신을 볼 수 없기 때문으로 추정합니다.
- 마지막 만료일이 2017년 6~8월인 라벨 사용자 542명(1.1%)은 라벨 이탈률이 75~90%로 높아 원인을 확인하지 못했습니다. 취소 행 때문은 아니었습니다.
- 만료일 이상치가 있습니다(2018년 이후 만료 606건, 최대 3,158일). 비중이 작아 처리하지 않았습니다.
- 요인 분석은 연관성이며 인과가 아닙니다. 자동갱신, 결제수단, 상품 길이, 가입 경로는 서로 얽혀 있을 수 있고, 교차 분석은 후속 과제입니다. payment_method_id와 registered_via는 비식별 코드라 의미를 알 수 없습니다.
- 유료 시작 사용자의 약 69%는 연령과 성별 정보가 없습니다. 정보가 없는 사용자의 이탈률이 낮았는데 이는 가입 경로와 관련된 차이로 보이며, 해석하지 않았습니다.
- 첫 구독 구간 안의 취소 기록 여부(had_cancel)는 갱신한 사용자에게만 기록될 수 있는 편향이 있어 결과 해석에서 제외했습니다.
- 첫 거래가 0원인지로 무료 시작을 정의했으므로, 프로모션이나 체험 여부는 데이터에서 직접 확인할 수 없습니다.
- 월별 유지율의 M1은 30일 상품 구조상 기계적으로 높게 나옵니다.

---

## 7. Repository Structure

```
music-subscription-churn-analysis/
│
├── data/                     # raw / sample 데이터는 Git에 포함하지 않음
│
├── figures/                  # 분석 결과 시각화
│   ├── cohort_retention_heatmap.png
│   ├── cohort_size_vs_m1.png
│   ├── survival_by_entry_type.png
│   ├── churn_by_entry_type.png
│   └── churn_by_factor.png
│
├── sql/
│   ├── 01_schema.sql
│   ├── 02_load.sql
│   ├── 03_build_transactions_all.sql
│   ├── 04_build_spells.sql
│   ├── 05_build_cohort.sql
│   ├── 06_cohort_by_entry_type.sql
│   ├── 07_churn_analysis.sql
│   └── checks/               # 데이터 점검·정의 검증 쿼리 (01 ~ 07)
│
├── src/
│   ├── sample_data.py        # 사용자 5% 해시 샘플링
│   ├── viz_cohort.py         # 코호트 시각화
│   └── viz_churn.py          # 생존곡선·이탈 요인 시각화
│
├── .env.example
├── .gitignore
├── README.md
└── requirements.txt
```

※ data/raw/, data/sample/은 Git에 포함하지 않았습니다.

---

## 8. How to Run

### Environment
- Python (가상환경 사용)
- PostgreSQL 18
- macOS 기준 (7-Zip 명령줄 도구 `7zz` 사용)

### 1. Clone repository

```bash
git clone https://github.com/eue6ne/music-subscription-churn-analysis.git
cd music-subscription-churn-analysis
```

### 2. Create virtual environment

```bash
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### 3. Prepare raw data

Kaggle 대회 페이지에서 규정에 동의한 뒤 아래 파일을 `data/raw/`에 내려받습니다. 압축을 풀지 않습니다.

- members_v3.csv.7z
- transactions.csv.7z
- transactions_v2.csv.7z
- train_v2.csv.7z

### 4. Sample users (5%)

```bash
brew install sevenzip
mkdir -p data/sample

for name in members_v3 transactions transactions_v2 train_v2; do
  7zz e -so data/raw/$name.csv.7z | python src/sample_data.py $name
done
```

완료되면 `data/raw/`는 삭제해도 됩니다. 샘플은 약 110MB입니다.

### 5. Set environment variables

`.env.example`을 복사해 `.env`를 만들고 본인의 값으로 수정합니다.

```
DB_HOST=localhost
DB_PORT=5432
DB_NAME=music_churn
DB_USER=your_username
```

### 6. Create database and run SQL

```bash
brew install postgresql@18
brew services run postgresql@18
createdb music_churn

psql music_churn -f sql/01_schema.sql
psql music_churn -f sql/02_load.sql
psql music_churn -f sql/03_build_transactions_all.sql
psql music_churn -f sql/04_build_spells.sql
psql music_churn -f sql/05_build_cohort.sql
psql music_churn -f sql/06_cohort_by_entry_type.sql
psql music_churn -f sql/07_churn_analysis.sql
```

정상 적재 시 행 수는 members 338,193 / transactions 1,075,399 / transactions_v2 71,538 / train_v2 48,429이고, `transactions_all`은 1,146,782행입니다.

### 7. Generate figures

```bash
python src/viz_cohort.py
python src/viz_churn.py
```

결과는 `figures/`에 저장됩니다.

### 8. (Optional) Data checks

`sql/checks/`의 쿼리를 번호 순서대로 실행하면 중복·이상치 점검과 라벨 대조를 재현할 수 있습니다.

---

## 9. Database Structure

원본 파일이 샘플링을 거쳐 PostgreSQL 테이블로 적재되고, 파생 테이블을 거쳐 시각화로 이어지는 흐름입니다.

```mermaid
flowchart LR
    subgraph RAW["data/raw (Kaggle .7z)"]
        r1["members_v3"]
        r2["transactions"]
        r3["transactions_v2"]
        r4["train_v2"]
    end

    S["src/sample_data.py<br/>사용자 5% 해시 샘플링"]

    subgraph DB["PostgreSQL music_churn"]
        members
        transactions
        transactions_v2
        train_v2
        transactions_all
        sub_events
        sub_spells
        sub_spells_labeled
        user_month_active
        cohort_retention
        cohort_retention_by_entry
        churn_features
        churn_by_factor
    end

    FIG["figures/*.png<br/>src/viz_cohort.py, src/viz_churn.py"]

    r1 & r2 & r3 & r4 --> S
    S --> members & transactions & transactions_v2 & train_v2
    transactions --> transactions_all
    transactions_v2 --> transactions_all
    transactions_all --> sub_events
    sub_events --> sub_spells --> sub_spells_labeled
    sub_events --> user_month_active
    user_month_active --> cohort_retention
    user_month_active --> cohort_retention_by_entry
    sub_events --> cohort_retention_by_entry
    sub_spells_labeled --> churn_features
    transactions_all --> churn_features
    members --> churn_features
    churn_features --> churn_by_factor
    cohort_retention --> FIG
    churn_features --> FIG
    churn_by_factor --> FIG
```

- train_v2는 이탈 정의를 검증하는 `sql/checks/`에서만 사용하며, 분석 테이블 생성에는 쓰지 않습니다.
- 파생 테이블은 모두 SQL 파일로 생성되며 다시 실행하면 처음부터 재생성됩니다.

---

## 10. Author

Personal Data Analysis Project  
2026

> 쿼리 설계와 README 초안은 Claude와 대화하며 작성했고, 모든 쿼리를 직접 실행해 결과를 확인했습니다.