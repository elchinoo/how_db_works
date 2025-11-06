#!/bin/bash

# Base directory for the presentation
export BASEDIR="$HOME/proj/presentations/pginternals"

# choose install prefix
export PREFIX="$BASEDIR/build"
export PGDATA="$BASEDIR/pgdata"

echo "Installing to prefix: ${PREFIX}"

cd postgresql-17.6

# clean any previous build artifacts if re-building
# make clean

# Recommended debug CFLAGS
export CFLAGS='-O0 -g3 -ggdb -fno-omit-frame-pointer -fno-inline'
export CXXFLAGS="$CFLAGS"
export LDFLAGS=''

# configure: enable debug + cassert + tap tests (helpful for dev), enable-depend
./configure \
  --prefix="$PREFIX" \
  --enable-debug \
  --enable-cassert \
  --enable-depend \
  --with-readline \
  --with-libxml \
  --with-libxslt

# build & install (use all CPUs)
make -j"$(nproc)"
make install

# initialize a data directory
"$PREFIX/bin/initdb" -D "$PGDATA" --auth=trust

# edit $PGDATA/postgresql.conf:

echo "
# Custom PostgreSQL configuration
listen_addresses = '0.0.0.0'
ssl = off

# Enabling log
logging_collector = on
log_destination = 'stderr'
log_directory = 'log'
log_filename = 'postgresql-%Y%m%d.log'
log_rotation_size = 50MB
log_statement = 'all'

" >> "$PGDATA/postgresql.conf"

#   listen_addresses = '0.0.0.0'       # if you want remote clients
#   port = 5432
#   ssl = off                          # IMPORTANT for sniffing if build had SSL enabled
#   logging_collector = on
#   log_statement = 'all'              # for verbose SQL logs (optional)

# start server
"$PREFIX/bin/pg_ctl" -D "$PGDATA" -l "$PGDATA/server.log" start

# check how Postgres was configured:
"$PREFIX/bin/pg_config" --configure   # prints configure options used in this binary

# verify debug symbols exist (example)
# Linux version
# readelf -S "$PREFIX/bin/postgres" | grep debug || echo "no DWARF sections visible?"
# Mac version
dwarfdump "$PREFIX/bin/postgres" | head -n 40
