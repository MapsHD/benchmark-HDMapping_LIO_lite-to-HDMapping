# hdmapping-lio-lite (mini_lio) for the benchmark: a header-only port of HDMapping
# step 1 lidar odometry. Its session runner mini_lio_run reads a Mandeye/HDMapping
# folder (*.laz + IMU *.csv) and writes an HDMapping-style session, no GUI.
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    cmake \
    git \
    ninja-build \
    libeigen3-dev \
    liblaszip-dev \
    && rm -rf /var/lib/apt/lists/*

# Version to benchmark: a branch, tag or commit. Pinned to a commit: with a branch
# name Docker reuses its cached clone and silently keeps an older version.
ARG MINI_LIO_REF=605cfb131c1c34d4127f0e6ea2c0ba4f55d3c7ee

WORKDIR /workspace
RUN git clone https://github.com/michalpelka/hdmapping-lio-lite.git && \
    cd hdmapping-lio-lite && \
    git checkout "$MINI_LIO_REF"

# Running --help fails the build if the binary cannot start.
WORKDIR /workspace/hdmapping-lio-lite
RUN cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release && \
    cmake --build build --target mini_lio_run && \
    ln -s /workspace/hdmapping-lio-lite/build/mini_lio_run /usr/local/bin/mini_lio_run && \
    mini_lio_run --help > /dev/null

CMD ["bash"]
