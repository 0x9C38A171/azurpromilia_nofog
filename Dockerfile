# nofog 构建镜像：mojo + aarch64-linux-musl 交叉工具链
# 构建前：把 aarch64-linux-musl-cross 打成 ./toolchain.tgz（仓库根；已 gitignore）
#   例: tar -czf toolchain.tgz -C toolchain aarch64-linux-musl-cross
# 构建: wslc build -t nofog-build:1.2.0 .
FROM glcr.b-data.ch/mojo/base:1.2.0

COPY toolchain.tgz /tmp/musl.tgz
RUN set -eux; \
    tar -xzf /tmp/musl.tgz -C /opt; \
    rm -f /tmp/musl.tgz; \
    /opt/aarch64-linux-musl-cross/bin/aarch64-linux-musl-gcc --version

ENV PATH="/opt/aarch64-linux-musl-cross/bin:${PATH}"
WORKDIR /work
