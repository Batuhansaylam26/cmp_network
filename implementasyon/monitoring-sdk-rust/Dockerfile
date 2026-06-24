FROM rustlang/rust:nightly-bookworm

RUN apt-get update && apt-get install -y libpcap-dev pkg-config

WORKDIR /usr/src/app

RUN if [ ! -f Cargo.toml ]; then \
    cargo init . && \
    echo 'pcap = "1.1.0"' >> Cargo.toml && \
    echo 'mysql = "24.0.0"' >> Cargo.toml; \
    fi

COPY . .

RUN cargo build --release

CMD ["./target/release/monitoring-sdk-rust"]