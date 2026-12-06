# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Voxblox (Oleynikova et al., IROS 2017): volumetric mapping library that incrementally builds a
Truncated Signed Distance Field (TSDF) from depth point clouds and derives an Euclidean Signed
Distance Field (ESDF) from it with an incremental wavefront (bucket-queue) propagation, for
on-board MAV planning. Meshes are extracted from the TSDF with incremental marching cubes.

ROS 1 catkin packages (C++11):

- `voxblox/` -- core library, no ROS dependency (catkin_simple only). `core/` (Block, Layer,
  TsdfMap, EsdfMap, voxel types), `integrator/` (TSDF integrators `simple|merged|fast`, ESDF
  integrator, occupancy/intensity, `merge_integration.h` for layer merging), `mesh/` (marching
  cubes, MeshIntegrator), `io/` (protobuf layer I/O, PLY output), `simulation/` (synthetic worlds
  used by tests and `simulation_eval`), `utils/` (timing, bucket queue, planning utils).
  Protobuf messages in `proto/voxblox/{Block,Layer}.proto`.
- `voxblox_ros/` -- nodes `tsdf_server`, `esdf_server` (inherits TsdfServer), `intensity_server`,
  `voxblox_eval`, `simulation_eval`, `visualize_tsdf`. Params documented in
  `docs/pages/The-Voxblox-Node.rst`; dataset launch files in `voxblox_ros/launch/`, sensor
  calibrations in `voxblox_ros/cfg/`.
- `voxblox_msgs/` -- Mesh / Layer messages and services (`FilePath`).
- `voxblox_rviz_plugin/` -- RViz display for `voxblox_msgs/Mesh`.

Key services on the node (private ns): `generate_mesh` (writes `mesh_filename` PLY),
`save_map` / `load_map` (`.vxblx` protobuf), `clear_map`, `publish_map`, `publish_pointclouds`.
With `verbose:=true` the node prints `timing::Timing::Print()` tables (integrate/TSDF, esdf,
mesh) after each mesh update and on `generate_mesh`.

## Build

Dependencies come from `voxblox_https.rosinstall` (catkin_simple, eigen_catkin, eigen_checks,
gflags_catkin, glog_catkin, minkindr, minkindr_ros, protobuf_catkin; numpy_eigen,
catkin_boost_python_buildtool, catkin_grpc are not needed by any voxblox package).

```bash
mkdir -p ~/catkin_ws/src && cd ~/catkin_ws
catkin init && catkin config --extend /opt/ros/noetic --cmake-args -DCMAKE_BUILD_TYPE=Release && catkin config --merge-devel
cd src && git clone https://github.com/ethz-asl/voxblox.git && wstool init . voxblox/voxblox_https.rosinstall && wstool update
catkin build voxblox_ros
catkin build voxblox --no-deps --catkin-make-args tests   # gtests -> devel/lib/voxblox/test_*
```

## Run

```bash
roslaunch voxblox_ros cow_and_lady_dataset.launch bag_file:=/path/to/data.bag
rosservice call /voxblox_node/generate_mesh
roslaunch voxblox_ros sim.launch     # simulation_eval: synthetic world, TSDF/ESDF error stats
```

Cow-and-Lady dataset (4.8 GB `data.bag`, plus GT pointcloud in `voxblox_cow_extras.zip`) is now
hosted at the ETH Research Collection, DOI 10.3929/ethz-b-000721636.

## Docker (replication)

Files added for the OSRR replication (no upstream file modified):

- `Dockerfile` -- `ros:noetic-ros-base-focal`, wstool deps, `catkin build voxblox_ros` + gtests.
- `docker/entrypoint.sh` -- sources the workspace, sets `ROS_MASTER_URI` from `ROS_MASTER_PORT`
  (default 11411).
- `docker/run_tests.sh` -- runs all `devel/lib/voxblox/test_*` gtests, prints `[tests] ...`.
- `docker/run_demo.sh` (default CMD) -- gtests; downloads the first 1.5 GB of the Cow-and-Lady
  bag into `/data` (HTTP range request), re-indexes the truncated bag
  (`docker/unindex_bag.py` + `rosbag reindex`), runs `esdf_server`
  (`docker/cow_and_lady_esdf.launch`) on `PLAY_SECONDS` of it, calls `generate_mesh` and
  `save_map`, prints the timing table and `[demo] RESULT: PASS|FAIL`. Outputs in `/data/out/`.

```bash
docker build --progress=plain -t osrr/ethz-asl__voxblox:demo .
docker run --rm --name osrr_voxblox -e ROS_MASTER_PORT=11411 -v $PWD/cache:/data osrr/ethz-asl__voxblox:demo
docker run --rm osrr/ethz-asl__voxblox:demo /voxblox_docker/run_tests.sh
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/ethz-asl__voxblox:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/ethz-asl__voxblox:demo osrr/ethz-asl__voxblox:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
