FROM rust:1.94-bookworm AS build
WORKDIR /src
COPY crates/schulpult-core/Cargo.toml crates/schulpult-core/
COPY crates/schulpult-core/src/ crates/schulpult-core/src/
COPY server/light-rs/Cargo.toml server/light-rs/Cargo.lock server/light-rs/
COPY server/light-rs/src/ server/light-rs/src/
RUN cargo build --locked --release --manifest-path server/light-rs/Cargo.toml --bins

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates libsecret-tools tzdata && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /src/server/light-rs/target/release/schulpult-light /app/schulpult-light
COPY --from=build /src/server/light-rs/target/release/school_fetch /app/school-fetch
ENV TZ=Europe/Vienna SCHULPULT_STATE=/state SCHULPULT_BIND=0.0.0.0:8790
EXPOSE 8790
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 CMD ["/app/schulpult-light", "healthcheck"]
USER 1000:1000
ENTRYPOINT ["/app/schulpult-light"]
