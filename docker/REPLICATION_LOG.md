---
venue: IROS
year: 2017
repo: ethz-asl__voxblox
url: https://github.com/ethz-asl/voxblox
commit: c8066b0
paper: "Voxblox: Incremental 3D Euclidean Signed Distance Fields for on-board MAV planning"
languages: C++ (Python only for docs)
ros: ROS 1 Noetic
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/entrypoint.sh, docker/run_tests.sh, docker/run_demo.sh, docker/cow_and_lady_esdf.launch, docker/unindex_bag.py
base_image: ros:noetic-ros-base-focal
gpu_required: "no"
data: downloaded first 1.5 GB (HTTP range) of the 4.8 GB Cow-and-Lady data.bag from ETH Research Collection (41.4 s, 906 point clouds), re-indexed and decompressed to 8.3 GB in the cache dir
demo: 10 voxblox core gtests, then esdf_server (TSDF+incremental ESDF, 5 cm voxels) on 41 s of Cow-and-Lady at real-time rate, generate_mesh -> PLY, save_map -> .vxblx, timing table printed
run_command: docker build --progress=plain -t osrr/ethz-asl__voxblox:demo . && docker run --rm --name osrr_voxblox -e ROS_MASTER_PORT=11411 -v /data/ecervera/replication_scratch/ethz-asl__voxblox/data:/data osrr/ethz-asl__voxblox:demo
result: success
result_detail: "gtests 10/10 binaries, 25/25 cases passed; Cow-and-Lady 41 s at 1x: 774/906 clouds integrated (integrate/fast 11.1 ms/cloud, preprocess 6.6 ms), 47 ESDF updates (155.6 ms mean), mesh 123406 vertices / 132738 faces PLY, map 37 MB .vxblx"
fixes: Cow-and-Lady bag moved to ETH Research Collection (DOI 10.3929/ethz-b-000721636); truncated range download re-indexed (zero index_pos + rosbag reindex); bz2 bag decompressed since on-the-fly decompression played ~3x slower than real time; sim time froze at first /clock so ESDF timer never fired -> use wall time; skipped numpy_eigen/catkin_boost_python_buildtool/catkin_grpc deps (unused)
image_size: 4.14 GB
build_minutes: 3
work_minutes: 35
date: "2026-12-05"
---

## Summary

Voxblox builds cleanly as a ROS 1 Noetic catkin workspace (dependencies from the upstream
`voxblox_https.rosinstall`, HEAD of each repo). All 10 core gtest binaries (25 test cases: TSDF/ESDF
integrators at 5 voxel sizes, layer merging, protobuf I/O, interpolator, bucket queue,
clear-spheres, layer utils) pass. The `esdf_server` node, configured as in the upstream
`cow_and_lady_dataset.launch`, was run headless on the first 41 s of the paper's own Cow-and-Lady
dataset at real-time rate. It integrated 774 of 906 RGB-D clouds (about 11 ms per cloud), ran 47
incremental ESDF updates, and exported a 123k-vertex mesh through the `generate_mesh` service.

## Repository

- `voxblox/`: core library (TSDF/ESDF/occupancy integrators, marching-cubes mesher, protobuf
  I/O, simulation worlds) and gtests in `voxblox/test/`.
- `voxblox_ros/`: `tsdf_server`, `esdf_server`, eval/sim nodes, dataset launch files and calibrations.
- `voxblox_msgs/`, `voxblox_rviz_plugin/`.
- No Dockerfile upstream. Install docs target Indigo/Kinetic/Melodic. The latest commits
  (c8066b0) build on Noetic without patches.
- Dependency commits used: catkin_simple 0e62848, eigen_catkin 3323b38, eigen_checks 22a6247,
  gflags_catkin fc38fc5, glog_catkin 40a9eda, minkindr 564f126, minkindr_ros 5528b04,
  protobuf_catkin 721a6cc.

## Steps

1. Read README/docs (`Installation.rst`, `Running-Voxblox.rst`), CMakeLists and launch files. Wrote `CLAUDE.md`.
2. Dataset: the old link `projects.asl.ethz.ch/datasets/doku.php?id=iros2017` now leads to an
   index page, and the old `robotics.ethz.ch/~asl-datasets/...` URL does not answer. The dataset is
   now on the ETH Research Collection (DOI 10.3929/ethz-b-000721636). `data.bag` there is
   4.8 GB, and the server supports HTTP range requests, so only the first 1.5 GB is downloaded.
3. Dockerfile: `ros:noetic-ros-base-focal`, apt deps (protobuf, glog/gflags, pcl_ros, cv_bridge,
   rviz for the rviz plugin), and wstool with the upstream rosinstall minus numpy_eigen,
   catkin_boost_python_buildtool and catkin_grpc (no voxblox package needs them).
   `catkin build voxblox_ros` then builds the gtests with `--catkin-make-args tests`. The first
   build succeeded (about 3 min, 2 packages with warnings only).
4. gtests: `docker/run_tests.sh` runs every `devel/lib/voxblox/test_*`. All of them passed on the first try.
5. Truncated bag: its header still points to an index past EOF. `docker/unindex_bag.py` sets
   `index_pos` to 0, and `rosbag reindex` then recovers 906 complete chunks (41.4 s, 906 clouds,
   4138 Vicon poses). I validated this first on a 300 MB slice (8.9 s, 212 clouds).
6. First demo run (compressed bag, `use_sim_time` + `--clock`): it passed (380 clouds, mesh
   124k vertices), but there were two problems. (a) bz2 decompression in `rosbag play` ran about
   3x slower than real time, so the 41 s bag took about 127 s. (b) The node's ROS time stayed
   frozen at the first `/clock` value, so the 1 s ESDF timer never fired and the timing table
   had no `esdf` rows.
   Fixes: `rosbag decompress` once during preparation (8.3 GB), and wall-clock time without
   `use_sim_time`. Voxblox only uses message stamps to look up poses, so wall time is enough.
7. Second run: 774/906 clouds integrated in real time (queue size 1, as upstream, so some
   clouds are dropped while the ESDF updates run), 47 ESDF updates, PASS.

## Result

```
[tests] gtest binaries: 10 passed, 0 failed ; test cases OK: 25, failed: 0
...
topics:      /camera/depth_registered/points            906 msgs    : sensor_msgs/PointCloud2
             /kinect/vrpn_client/estimated_transform   4138 msgs    : geometry_msgs/TransformStamped
[demo] step 3/3: esdf_server on the bag (PLAY_SECONDS=0, 0=all; rate 1.0; voxel 0.05 m)
[demo] calling /voxblox_node/generate_mesh
[INFO] Mesh Timings:
SM Timing
-----------
esdf                        47  07.311621  (00.155566 +- 00.112839)  [00.000007,00.515776]
esdf/propagate_tsdf         47  00.477645  (00.010163 +- 00.012237)  [00.000001,00.067545]
esdf/raise_esdf             47  01.555988  (00.033106 +- 00.018411)  [00.000001,00.069264]
esdf/update_esdf            47  05.277810  (00.112294 +- 00.091590)  [00.000001,00.430397]
inserting_missed_blocks    774  00.000486  (00.000001 +- 00.000000)  [00.000000,00.000011]
integrate/fast             774  08.580009  (00.011085 +- 00.001478)  [00.004541,00.024103]
mesh/generate                1  00.012073
mesh/output                  1  00.366060
mesh/publish                 1  00.009091
ptcloud_preprocess         774  05.077932  (00.006561 +- 00.003656)  [00.003239,00.017117]
Finished integrating in 0.012125 seconds, have 518 blocks.
-rw-r--r-- 1 root root 37466984 /data/out/cow_and_lady.vxblx
-rw-r--r-- 1 root root 10795080 /data/out/cow_and_lady_mesh.ply
[demo] pointclouds integrated: 774; mesh: /data/out/cow_and_lady_mesh.ply vertices=123406 faces=132738
[demo] RESULT: PASS
```

Timings are in seconds (count, total, mean +- std, [min,max]). The machine was shared with
other replications. Fast TSDF integration takes about 11 ms per 640x480 cloud at 5 cm voxels,
which is the same order as the paper's reported values. The outputs are in
`/data/ecervera/replication_scratch/ethz-asl__voxblox/data/out/` (mesh PLY, vxblx map, node log).
The full console logs are `demo_run1.log` and `demo_run2.log`, and the build log is `build.log`,
all in the scratch dir.

## How to reproduce

```bash
git clone --recurse-submodules -b osrr-replication https://github.com/OpenSourceRoboticsRepos/ethz-asl__voxblox.git
cd ethz-asl__voxblox
docker build --progress=plain -t osrr/ethz-asl__voxblox:demo .
# gtests only (no data):
docker run --rm --name osrr_voxblox osrr/ethz-asl__voxblox:demo /voxblox_docker/run_tests.sh
# full demo (downloads 1.5 GB into the mounted dir on first run, ~10 GB disk incl. decompressed bag):
docker run --rm --name osrr_voxblox -e ROS_MASTER_PORT=11411 -v /path/to/cache:/data osrr/ethz-asl__voxblox:demo
# options: -e PLAY_SECONDS=20 -e PLAY_RATE=0.5 -e VOXEL_SIZE=0.1 -e DECOMPRESS=0 -e BAG_BYTES=...
```

## Limitations / notes

- Only the first 41 s of the roughly 2.5 min Cow-and-Lady sequence are used (about 1/3 of
  `data.bag`). No accuracy evaluation against `cow_and_lady_gt.ply` was run (`voxblox_eval`
  exists for that, but it needs the full sequence for a meaningful comparison).
- The rosinstall dependencies are cloned at HEAD, not pinned. The commits used are listed above
  and saved in the image at `/catkin_ws/dep_commits.txt`.
- Preparing the bag takes about 5 min on the first run (reindex 2.5 min + decompress) and needs
  about 10 GB of disk in the mounted dir. Files there are created as root.
- ROS 1 uses no DDS, so isolation comes from a private roscore on port `ROS_MASTER_PORT` (11411)
  inside the container (no `--net host`).
- CPU only; no GPU path exists or is needed.
