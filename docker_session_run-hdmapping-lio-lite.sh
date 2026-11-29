#!/bin/bash
# Runs hdmapping-lio-lite (mini_lio_run) on a ROS 1 bag or an HDMapping-format
# folder and stores the HDMapping session:
#
#   1. Convert the bag to HDMapping (Mandeye) format with mandeye_to_bag's
#      rosbag_to_mandeye (image mandeye-ws_noetic, built from
#      https://github.com/MapsHD/mandeye_to_bag with --target ros1).
#      Skipped when the input is a folder already in HDMapping format.
#   2. Run mini_lio_run and save the session to
#      <output_dir>/output_hdmapping-HDMapping_LIO_lite.
#
# Usage:
#   ./docker_session_run-hdmapping-lio-lite.sh <input.bag | hdmapping_dir> <output_dir>
#
# Environment variables:
#   MINI_LIO_ARGS     - extra mini_lio_run options, e.g. "--vqf --iters 10".
#                       Default: none, i.e. mini_lio_run's defaults, which follow
#                       HDMapping step 1 (Madgwick/Fusion AHRS, 100 LM iterations,
#                       first file dropped).
#   POINTCLOUD_TOPIC  - Livox point cloud topic in the bag (default: /livox/lidar)
#   IMU_TOPIC         - IMU topic in the bag (default: /livox/imu)

set -e

IMAGE_NAME='hdmapping-lio-lite_standalone'
CONVERT_IMAGE='mandeye-ws_noetic'
OUTPUT_NAME='output_hdmapping-HDMapping_LIO_lite'
CONVERTED_NAME='converted_to_hdmapping'

POINTCLOUD_TOPIC="${POINTCLOUD_TOPIC:-/livox/lidar}"
IMU_TOPIC="${IMU_TOPIC:-/livox/imu}"
MINI_LIO_ARGS="${MINI_LIO_ARGS:-}"

usage() {
  echo "Usage: $0 <input.bag | hdmapping_dir> <output_dir>"
  echo
  echo "  input.bag     : ROS 1 bag — converted to HDMapping format first"
  echo "  hdmapping_dir : folder already in HDMapping (Mandeye) format — no conversion"
  echo
  echo "  MINI_LIO_ARGS     - extra mini_lio_run options (default: none)"
  echo "  POINTCLOUD_TOPIC  - Livox point cloud topic (default: /livox/lidar)"
  echo "  IMU_TOPIC         - IMU topic (default: /livox/imu)"
  exit 1
}

[[ "$1" == "-h" || "$1" == "--help" || $# -ne 2 ]] && usage

DATASET_HOST_PATH=$(realpath "$1")
OUTPUT_HOST_DIR=$(realpath -m "$2")

if [[ -d "$DATASET_HOST_PATH" ]]; then
  INPUT_IS_DIR=1
  if ! compgen -G "$DATASET_HOST_PATH/*.laz" > /dev/null || ! compgen -G "$DATASET_HOST_PATH/*.csv" > /dev/null; then
    echo "Error: $DATASET_HOST_PATH is not in HDMapping (Mandeye) format"
    echo "       (expected point clouds *.laz and IMU *.csv, e.g. pointcloud_0000.laz, imu_0000.csv)"
    exit 1
  fi
elif [[ -f "$DATASET_HOST_PATH" ]]; then
  INPUT_IS_DIR=0
else
  echo "Error: input does not exist: $DATASET_HOST_PATH"
  exit 1
fi
REQUIRED_IMAGES=("$IMAGE_NAME")
[[ "$INPUT_IS_DIR" == "0" ]] && REQUIRED_IMAGES+=("$CONVERT_IMAGE")
for image in "${REQUIRED_IMAGES[@]}"; do
  if ! docker image inspect "$image" > /dev/null 2>&1; then
    echo "Error: docker image '$image' not found."
    [[ "$image" == "$CONVERT_IMAGE" ]] && echo "Build it from https://github.com/MapsHD/mandeye_to_bag: docker build -t $CONVERT_IMAGE --target ros1 ."
    [[ "$image" == "$IMAGE_NAME" ]] && echo "Build it in this repository: docker build -t $IMAGE_NAME ."
    exit 1
  fi
done

mkdir -p "$OUTPUT_HOST_DIR"
DATASET_DIR=$(dirname "$DATASET_HOST_PATH")
DATASET_FILE=$(basename "$DATASET_HOST_PATH")

echo "Input         : $DATASET_HOST_PATH ($([[ $INPUT_IS_DIR == 1 ]] && echo 'HDMapping-format folder, no conversion' || echo 'ROS 1 bag, converted first'))"
echo "Output dir    : $OUTPUT_HOST_DIR/$OUTPUT_NAME"
echo "Options       : ${MINI_LIO_ARGS:-mini_lio_run defaults}"

# ---------- 1. bag -> HDMapping (Mandeye) format ----------
if [[ "$INPUT_IS_DIR" == "1" ]]; then
  echo "=== [1/2] Input is already in HDMapping format, skipping the conversion ==="
  HDMAPPING_INPUT_HOST="$DATASET_HOST_PATH"
else
  echo "=== [1/2] Converting the bag to HDMapping format ==="
  HDMAPPING_INPUT_HOST="$OUTPUT_HOST_DIR/$CONVERTED_NAME"
  rm -rf "$HDMAPPING_INPUT_HOST"
  mkdir -p "$HDMAPPING_INPUT_HOST"
  docker run --rm \
    --user 1000:1000 \
    -v "$DATASET_DIR":/mandeye_ws/dataset:ro \
    -v "$HDMAPPING_INPUT_HOST":/mandeye_ws/output \
    "$CONVERT_IMAGE" \
    /bin/bash -c "
      set -e
      source /opt/ros/noetic/setup.bash
      source /mandeye_ws/devel/setup.bash
      rosrun mandeye_to_rosbag1 rosbag_to_mandeye /mandeye_ws/dataset/$DATASET_FILE /mandeye_ws/output \
        --pointcloud_topic $POINTCLOUD_TOPIC --imu_topic $IMU_TOPIC
    "
fi

# ---------- 2. mini_lio_run ----------
# mini_lio_run reads only the top-level *.laz/*.las and *.csv of the input and
# writes only to -o, so the input is mounted read-only.
echo "=== [2/2] Running hdmapping-lio-lite (mini_lio_run) ==="
rm -rf "$OUTPUT_HOST_DIR/$OUTPUT_NAME"
docker run --rm \
  --user 1000:1000 \
  -v "$HDMAPPING_INPUT_HOST":/input:ro \
  -v "$OUTPUT_HOST_DIR":/output \
  "$IMAGE_NAME" \
  /bin/bash -c "
    set -e
    mini_lio_run /input -o /output/$OUTPUT_NAME $MINI_LIO_ARGS

    # mini_lio_run writes HDMapping step 1's names: session.mjs with
    # session_poses.mrp and session_ini_poses.mri. The benchmark, like every other
    # algorithm's output_hdmapping-* folder, uses session.json with poses.reg and
    # lio_initial_poses.reg and nothing else. Same renaming as
    # benchmark-HDMapping_LIO-to-HDMapping.
    cd /output/$OUTPUT_NAME
    if [[ -f session.mjs ]]; then
      mv session_poses.mrp poses.reg
      mv session_ini_poses.mri lio_initial_poses.reg
      sed -e 's/session_poses\.mrp/poses.reg/g' -e 's/session_ini_poses\.mri/lio_initial_poses.reg/g' \
        session.mjs > session.json
      rm session.mjs
      echo '[session] session.mjs, session_poses.mrp, session_ini_poses.mri replaced by session.json, poses.reg, lio_initial_poses.reg'
    else
      echo 'ERROR: mini_lio_run did not write session.mjs'
      exit 1
    fi
  "

echo "=== DONE === Results in: $OUTPUT_HOST_DIR/$OUTPUT_NAME"
