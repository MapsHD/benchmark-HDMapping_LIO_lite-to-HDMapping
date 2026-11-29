# benchmark-HDMapping_LIO_lite-to-HDMapping

Runs [hdmapping-lio-lite](https://github.com/michalpelka/hdmapping-lio-lite) (`mini_lio`), a
header-only port of HDMapping step 1 lidar odometry, in the HDMapping benchmark and saves its
result as an HDMapping session (`output_hdmapping-HDMapping_LIO_lite`).

## Build

```bash
docker build -t hdmapping-lio-lite_standalone .
```

The hdmapping-lio-lite version is pinned in the `Dockerfile` (`MINI_LIO_REF`).

## Run

```bash
./docker_session_run-hdmapping-lio-lite.sh <input.bag | hdmapping_dir> <output_dir>
```

- `hdmapping_dir`: a folder in HDMapping (Mandeye) format, `*.laz` + IMU `*.csv`. The benchmark
  passes the `<bag>-hdmapping` folder prepared in its step 1.
- `input.bag`: a ROS 1 bag, converted to HDMapping format first with
  [mandeye_to_bag](https://github.com/MapsHD/mandeye_to_bag) (image `mandeye-ws_noetic`).

`mini_lio_run` runs with its defaults, which follow HDMapping step 1 (Madgwick/Fusion AHRS,
100 LM iterations per chunk, first file dropped). Extra options go in `MINI_LIO_ARGS`, e.g.
`MINI_LIO_ARGS="--vqf --iters 10"`.

The session files are renamed to the benchmark's names, as in
`benchmark-HDMapping_LIO-to-HDMapping`: `session.json`, `poses.reg`, `lio_initial_poses.reg`.

## Orchestration entry

```
NON_ROS | benchmark-HDMapping_LIO_lite-to-HDMapping | hdmapping-lio-lite | HDMapping_LIO_lite | hdmapping
```
