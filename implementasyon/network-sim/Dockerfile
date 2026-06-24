FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    cmake \
    make \
    gcc \
    g++ \
    git \
    pkg-config \
    libfftw3-dev \
    libmbedtls-dev \
    libsctp-dev \
    libzmq3-dev \
    libconfig++-dev \
    curl \
    libboost-program-options-dev \
    libboost-test-dev \
    libboost-thread-dev \
    libboost-system-dev \
    libpcsclite-dev \
    libusb-1.0-0-dev \
    iproute2 \
    net-tools \
    iputils-ping \
    iptables \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /usr/src
RUN git clone https://github.com/srsran/srsRAN_4G.git && \
    cd srsRAN_4G && \
    mkdir build && cd build && \
    cmake ../ && \
    make -j$(nproc) && \
    make install && \
    ldconfig

RUN cd /usr/src/srsRAN_4G/build && srsran_install_configs.sh user

WORKDIR /etc/srsran

ENTRYPOINT ["tail", "-f", "/dev/null"]