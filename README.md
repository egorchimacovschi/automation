# automation

A small workshop project for practicing **Docker** and **GitHub Actions**: a C program is compiled inside a multi-stage Docker image, and a CI/CD workflow lints the repository, tests the program, and publishes the image to the GitHub Container Registry (ghcr.io).

## Project structure

```
.
├── .github/
│   ├── dependabot.yml           # Weekly github-actions updates
│   └── workflows/
│       └── c-pipeline.yml       # lint -> test -> build-and-push
├── .clang-format                # Explicit LLVM formatting style
├── .dockerignore
├── .gitignore
├── .pre-commit-config.yaml      # clang-format, trailing-whitespace, end-of-file-fixer
├── Dockerfile                   # Multi-stage: build, then a scratch runtime
├── README.md
└── test.c                       # The C program that runs inside the container
```

## The Dockerfile

The [Dockerfile](Dockerfile) uses two stages:

1. **`build`** (`ubuntu:22.04`) installs `gcc` and `libc6-dev`, then compiles `test.c` statically with `gcc -Wall -Wextra -Werror -static`.
2. **runtime** (`scratch`) copies only `/src/test` to `/test`, runs as `USER 65534:65534`, and starts it with `CMD ["/test"]`.

Static linking is what makes the `scratch` runtime possible: the binary needs no shared libraries, and the final image contains no compiler, shell, or package manager.

## Running locally

Build the image (the `.` means "use the Dockerfile in the current folder"):

```bash
docker build -t test_workshop .
```

Run it:

```bash
docker run --rm test_workshop
```

- `-t` / `--tag` gives the image a name (`name:tag`, tag defaults to `latest`)
- `--rm` removes the container after it exits
- add `-it` if the program reads input from the keyboard

After changing `test.c`, rebuild the image before running it again.

List your local images:

```bash
docker images
```

## Pre-commit

Install the hook once per clone, then run it manually whenever you want:

```bash
pip install pre-commit
pre-commit install
pre-commit run --all-files
```

The hooks are defined in [.pre-commit-config.yaml](.pre-commit-config.yaml): `clang-format` (using [.clang-format](.clang-format)), `trailing-whitespace`, and `end-of-file-fixer`. The `clang-format` hook keeps `test.c` in the explicit LLVM style.

## CI/CD with GitHub Actions

The workflow in [.github/workflows/c-pipeline.yml](.github/workflows/c-pipeline.yml) runs on every push to `main` and on every pull request that targets `main`. It has three jobs:

1. **`lint`** installs `pre-commit` and runs `pre-commit run --all-files`.
2. **`test`** needs `lint`; it compiles with `gcc -Wall -Wextra -Werror`, runs `./test`, and then builds the Docker image without pushing so Dockerfile problems fail the pull request.
3. **`build-and-push`** needs `test` and runs only on a push to `main` (`if: github.event_name == 'push' && github.ref == 'refs/heads/main'`). It logs in to `ghcr.io` with the automatic `GITHUB_TOKEN`, builds with Docker Buildx, and pushes two tags:
   - `latest`
   - the full commit SHA

The workflow has top-level `permissions: contents: read`; only `build-and-push` adds `packages: write`. Image layers are cached in GitHub Actions with `cache-from` / `cache-to` using `type=gha`. [.github/dependabot.yml](.github/dependabot.yml) checks for new `github-actions` versions weekly.

## Pulling the published image

```bash
docker pull ghcr.io/egorchimacovschi/automation/test:latest
docker run --rm ghcr.io/egorchimacovschi/automation/test:latest
```

Each push to `main` also publishes the full commit SHA as a tag:

```bash
docker pull ghcr.io/egorchimacovschi/automation/test:<full-commit-sha>
```

> New packages on ghcr.io are **private** by default. Either log in first (`docker login ghcr.io`) or make the package public from its settings page on GitHub.

## Lessons learned / common mistakes

- **Image names must be exact:** `unbuntu` → `ubuntu`. Docker will fail with *"repository does not exist"* on a typo.
- **`EXEC` is not a Dockerfile instruction.** Use `RUN` (build time), `CMD` or `ENTRYPOINT` (container start).
- **JSON-form `CMD` doesn't use a shell.** `CMD ["gcc test.c -o test && ./test"]` won't work; use `CMD ["sh", "-c", "..."]` or the plain shell form.
- **Compile at build time, not at startup.** `RUN gcc ...` + `CMD ["./test"]` is faster and catches errors early.
- **In GitHub Actions, `context` is relative to the repository root**, not to the workflow file. `context: ../../test` fails; `context: .` is correct.
- **Multi-stage builds keep the runtime image minimal and compiler-free.** The `build` stage carries `gcc` and `libc6-dev`; the `scratch` runtime stage receives only the statically linked binary, so the shipped image has no compiler or shell to exploit.
