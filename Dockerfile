# Stage 1: build the statically linked binary
FROM ubuntu:22.04 AS build

RUN apt-get update && \
    apt-get install -y --no-install-recommends gcc libc6-dev && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY test.c .

RUN gcc -Wall -Wextra -Werror -static test.c -o test

# Stage 2: run only the binary, with no compiler or shell in the image
FROM scratch

COPY --from=build /src/test /test
USER 65534:65534
CMD ["/test"]
