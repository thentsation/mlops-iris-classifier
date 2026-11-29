# syntax=docker/dockerfile:1
# The Telvax version of docker/Dockerfile: the model is trained while the image is built (as `RUN python src/main.py`),
# then the service is one binary in a distroless image, with the model next to it.
#   docker build -f docker/telvax.Dockerfile -t mlops-iris-telvax .            (after `dvc pull`)
#   docker build -f docker/telvax.Dockerfile --target test .                   (the tests, for CI)
# Until the packages are in the registry (telvax/telvax#390), a registry made from their repositories can be put in
# telvax/.registry and named with --build-arg TVPM_REGISTRY=/app/telvax/.registry.

ARG TELVAX_IMAGE=ghcr.io/telvax/telvax:latest
FROM ${TELVAX_IMAGE} AS builder
ARG TVPM_REGISTRY=https://telvax.github.io/registry
ENV TVPM_REGISTRY=${TVPM_REGISTRY}
WORKDIR /app/telvax
COPY telvax/ ./
COPY data/iris.csv /app/data/iris.csv
RUN tvpm install
RUN tvpm run main --model-path /out/models/iris_classifier.tvxmodel
RUN telvax build --serve src/service.tvx -o /out/service

FROM builder AS test
RUN for f in src/*_test.tvx; do telvax test "$f" || exit 1; done

FROM gcr.io/distroless/base-nossl-debian12:nonroot
# Without OpenSSL, which the binary does not use (the libssl3 of cc-debian12 keeps CVEs that scanners flag).
COPY --from=builder /lib/*-linux-gnu/libgcc_s.so.1 /usr/lib/
ARG APP_VERSION=0.0.0-dev
ENV APP_VERSION=${APP_VERSION}
COPY --from=builder /out/service /service
COPY --from=builder /out/models /models
ENV PORT=3000 MODEL_PATH=/models/iris_classifier.tvxmodel
EXPOSE 3000
HEALTHCHECK --interval=10s --timeout=4s --start-period=10s CMD ["/service", "--healthcheck", "/readyz"]
USER 65532:65532
ENTRYPOINT ["/service"]
