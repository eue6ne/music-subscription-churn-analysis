import sys
import zlib

import pandas as pd

KEEP_RATIO = 20  # 1 / 20 = 5% 샘플링


def keep(msno):
    # 사용자 ID(msno)를 정수로 변환 20으로 나눈 나머지가 0이면 선택
    return zlib.crc32(msno.encode()) % KEEP_RATIO == 0


def sample_stream(dst, chunksize = 500_000):
    first = True
    for chunk in pd.read_csv(sys.stdin, chunksize = chunksize):
        sampled = chunk[chunk["msno"].map(keep)]
        sampled.to_csv(dst, mode = "w" if first else "a", header = first, index = False)
        first = False


if __name__ == "__main__":
    name = sys.argv[1]
    sample_stream(f"data/sample/{name}.csv")
    print(name, "done")