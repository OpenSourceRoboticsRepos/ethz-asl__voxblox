# Voxblox (IROS 2017) -- ROS 1 Noetic catkin workspace: voxblox core + gtests, voxblox_ros servers.
#
# Build (from the repo root):
#   docker build --progress=plain -t osrr/ethz-asl__voxblox:demo .
#
# Run the core gtests only (no data needed):
#   docker run --rm --name osrr_voxblox osrr/ethz-asl__voxblox:demo /voxblox_docker/run_tests.sh
#
# Full demo: gtests + esdf_server on the first ~1.5 GB of the Cow-and-Lady bag (downloaded
# automatically into /data if missing; mount a host dir there to cache it), then
# generate_mesh -> /data/out/cow_and_lady_mesh.ply, TSDF/ESDF/mesh timings printed:
#   docker run --rm --name osrr_voxblox -e ROS_MASTER_PORT=11411 \
#       -v /path/to/cache:/data osrr/ethz-asl__voxblox:demo
#   (env: PLAY_SECONDS=0 (=all ~46 s of the partial bag), PLAY_RATE=1.0, VOXEL_SIZE=0.05)
#
# Interactive shell:
#   docker run --rm -it osrr/ethz-asl__voxblox:demo bash

FROM ros:noetic-ros-base-focal

ENV DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-c"]

RUN apt-get update && apt-get install -y --no-install-recommends \
        python3-wstool python3-catkin-tools python3-vcstool git curl ca-certificates unzip \
        autoconf automake libtool protobuf-compiler libprotobuf-dev protobuf-c-compiler \
        libgoogle-glog-dev libgflags-dev ros-noetic-cmake-modules \
        ros-noetic-cv-bridge ros-noetic-interactive-markers ros-noetic-pcl-conversions \
        ros-noetic-pcl-ros ros-noetic-tf ros-noetic-tf-conversions ros-noetic-eigen-conversions \
        ros-noetic-rviz ros-noetic-rosbag ros-noetic-rosservice ros-noetic-dynamic-reconfigure \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /catkin_ws
COPY . /catkin_ws/src/voxblox
# Upstream voxblox_https.rosinstall minus numpy_eigen / catkin_boost_python_buildtool /
# catkin_grpc, which none of the voxblox packages depend on (grpc alone is a ~30 min build).
RUN python3 - <<'PY'
import yaml
d = yaml.safe_load(open('/catkin_ws/src/voxblox/voxblox_https.rosinstall'))
d = [e for e in d if e['git']['local-name'] not in ('numpy_eigen','catkin_boost_python_buildtool','catkin_grpc')]
yaml.safe_dump(d, open('/tmp/deps.rosinstall','w'))
PY
RUN cd src && wstool init . /tmp/deps.rosinstall && wstool update -j4 \
    && for d in */; do (cd $d && [ -d .git ] && echo "$d $(git rev-parse --short HEAD)"); done | tee /catkin_ws/dep_commits.txt

RUN source /opt/ros/noetic/setup.bash \
    && catkin init && catkin config --extend /opt/ros/noetic \
        --cmake-args -DCMAKE_BUILD_TYPE=Release && catkin config --merge-devel \
    && catkin build --no-status voxblox_ros 2>&1 | tail -n 60

# Build the voxblox gtests (catkin_add_gtest targets).
RUN source /catkin_ws/devel/setup.bash \
    && catkin build --no-status voxblox --no-deps --catkin-make-args tests 2>&1 | tail -n 30 \
    && ls /catkin_ws/devel/lib/voxblox/

COPY docker /voxblox_docker
RUN chmod +x /voxblox_docker/*.sh
ENTRYPOINT ["/voxblox_docker/entrypoint.sh"]
CMD ["/voxblox_docker/run_demo.sh"]
