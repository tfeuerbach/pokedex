# syntax=docker/dockerfile:1
ARG BUILDER_IMAGE="hexpm/elixir:1.18.4-erlang-27.3.4.10-ubuntu-noble-20260324"
ARG RUNNER_IMAGE="ubuntu:noble"

FROM ${BUILDER_IMAGE} AS builder

RUN apt-get update -y && apt-get install -y build-essential git nodejs npm \
    && apt-get clean && rm -f /var/lib/apt/lists/*_*

WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

ENV MIX_ENV=prod

COPY mix.exs mix.lock ./
RUN mix deps.get --only prod && mix deps.compile

COPY config config
COPY lib lib
COPY priv priv
COPY assets assets
RUN npm install --prefix assets
COPY rel rel

RUN mix assets.deploy
RUN SECRET_KEY_BASE=dummy_build_key_not_used_at_runtime mix pokemon.seed
RUN mix release

FROM ${RUNNER_IMAGE}

RUN apt-get update -y && \
  apt-get install -y libstdc++6 openssl ca-certificates \
  && apt-get clean && rm -f /var/lib/apt/lists/*_*

WORKDIR /app

RUN groupadd --gid 10001 app && \
    useradd --uid 10001 --gid app --shell /bin/bash --create-home app

COPY --from=builder --chown=10001:10001 /app/_build/prod/rel/pokedex ./

USER app

ENV HOME=/app
ENV LANG=en_US.UTF-8
ENV REPLACE_OS_VARS=true

EXPOSE 4000

CMD ["bin/server"]
