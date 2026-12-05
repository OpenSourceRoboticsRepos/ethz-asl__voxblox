#!/bin/bash
# Voxblox headless demo: gtests + esdf_server on a portion of the Cow-and-Lady bag.
set -u
source /catkin_ws/devel/setup.bash
DATA=${DATA_DIR:-/data}; mkdir -p "$DATA/out" "$DATA/work"
BAG_URL=${BAG_URL:-https://www.research-collection.ethz.ch/server/api/core/bitstreams/bfb68f88-fcb2-4e09-aa53-434d9162cef5/content}
BAG_BYTES=${BAG_BYTES:-1500000000}
PLAY_SECONDS=${PLAY_SECONDS:-0}; PLAY_RATE=${PLAY_RATE:-1.0}; VOXEL_SIZE=${VOXEL_SIZE:-0.05}   # PLAY_SECONDS=0: whole (partial) bag
RES=0

echo "[demo] step 1/3: voxblox core gtests"
/voxblox_docker/run_tests.sh || RES=1

echo "[demo] step 2/3: prepare Cow-and-Lady bag (first $BAG_BYTES bytes of the 4.8 GB data.bag)"
RAW=$DATA/cow_partial.bag; BAG=$DATA/work/cow_partial.bag
if [ ! -s "$BAG" ]; then
  if [ ! -s "$RAW" ] || [ "$(stat -c %s "$RAW")" -lt "$BAG_BYTES" ]; then
    curl -fL -r 0-$((BAG_BYTES-1)) -o "$RAW" "$BAG_URL" || { echo "[demo] RESULT: FAIL (download)"; exit 1; }
  fi
  # A truncated bag still points at an index past EOF: zero index_pos so rosbag treats it as
  # unindexed, then let `rosbag reindex` rebuild the index from the complete chunks.
  python3 /voxblox_docker/unindex_bag.py "$RAW"
  rosbag reindex --output-dir "$DATA/work" "$RAW" 2>&1 | tr "\r" "\n" | tail -n 2
fi
# The bag is bz2-compressed; decompressing on the fly in `rosbag play` is ~3x slower than real
# time, so decompress once (~8.3 GB) to play at the true 30 Hz sensor rate.
if [ "${DECOMPRESS:-1}" = 1 ] && rosbag info "$BAG" | grep -q "compression:  bz2"; then
  rosbag decompress "$BAG" 2>&1 | tr "\r" "\n" | tail -n 1 && rm -f "$DATA/work/cow_partial.orig.bag"
fi
rosbag info "$BAG" | head -n 20

echo "[demo] step 3/3: esdf_server on the bag (PLAY_SECONDS=$PLAY_SECONDS, 0=all; rate $PLAY_RATE; voxel $VOXEL_SIZE m)"
MESH=$DATA/out/cow_and_lady_mesh.ply; rm -f "$MESH"
LOG=$DATA/out/voxblox_node.log
roscore -p "$ROS_MASTER_PORT" >/dev/null 2>&1 & CORE=$!
sleep 4
roslaunch /voxblox_docker/cow_and_lady_esdf.launch voxel_size:=$VOXEL_SIZE mesh_file:=$MESH > "$LOG" 2>&1 & LAUNCH=$!
for i in $(seq 60); do rosservice list 2>/dev/null | grep -q /voxblox_node/generate_mesh && break; sleep 1; done
rosservice list 2>/dev/null | grep -q /voxblox_node/generate_mesh || { cat "$LOG"; echo "[demo] RESULT: FAIL (voxblox_node did not start)"; exit 1; }
DUR=(); [ "$PLAY_SECONDS" != 0 ] && DUR=(-u "$PLAY_SECONDS")
rosbag play -q -r "$PLAY_RATE" "${DUR[@]}" "$BAG" \
  --topics /camera/depth_registered/points /kinect/vrpn_client/estimated_transform
sleep 5
echo "[demo] calling /voxblox_node/generate_mesh"
timeout 300 rosservice call /voxblox_node/generate_mesh
timeout 120 rosservice call /voxblox_node/save_map "file_path: '$DATA/out/cow_and_lady.vxblx'" || true
sleep 2
kill -INT $LAUNCH; wait $LAUNCH 2>/dev/null; kill -INT $CORE; wait $CORE 2>/dev/null

NINT=$(grep -c "Finished integrating" "$LOG")
LASTBLK=$(grep "Finished integrating" "$LOG" | tail -n1)
echo "----- last timing table printed by voxblox_node:"
awk '/Mesh Timings:/{buf=""; p=1} p{buf=buf"\n"$0} END{print buf}' "$LOG" | head -n 40
echo "----- integration log (first/last):"
grep "Finished integrating" "$LOG" | head -n 2; echo "$LASTBLK"
NVERT=0; NFACE=0
if [ -s "$MESH" ]; then
  NVERT=$(head -c 2000 "$MESH" | grep -a "element vertex" | awk '{print $3}')
  NFACE=$(head -c 2000 "$MESH" | grep -a "element face" | awk '{print $3}')
  ls -la "$MESH" "$DATA/out/cow_and_lady.vxblx" 2>/dev/null
fi
echo "[demo] pointclouds integrated: $NINT; mesh: $MESH vertices=$NVERT faces=$NFACE"
if [ "$RES" -eq 0 ] && [ "$NINT" -gt 0 ] && [ "${NVERT:-0}" -gt 0 ]; then
  echo "[demo] RESULT: PASS"; exit 0
else
  echo "[demo] RESULT: FAIL"; exit 1
fi
