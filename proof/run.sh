#!/bin/bash
# Runs test::server with each certificate at each clock, twice.
# Run from the repository root after `cargo test --lib --no-run`.
set -u
BIN=$(cargo test --lib --no-run 2>&1 | sed -n 's/.*Executable unittests src\/lib.rs (\(.*\))/\1/p')
echo "binary: $BIN"
FT=/usr/lib/x86_64-linux-gnu/faketime/libfaketime.so.1
cp tests/cert.pem /tmp/present.pem
mkdir -p proof-out
printf 'cert\tclock\trun\tclock_seen\tresult\treason\n' > proof-out/table.tsv
for cert in present replaced; do
  if [ $cert = present ]; then cp /tmp/present.pem tests/cert.pem; else cp proof/cert.pem tests/cert.pem; fi
  echo "== $cert: $(sha256sum tests/cert.pem | cut -c1-16) $(openssl x509 -in tests/cert.pem -noout -enddate)"
  for at in now +0 "2026-11-25 12:00:00" "2026-11-27 12:00:00" "2027-12-26 12:00:00" "2036-12-22 12:00:00" "2036-12-24 12:00:00"; do
    for run in 1 2; do
      log="proof-out/$cert-$(echo "$at" | tr ' :+' '_-p')-$run.log"
      if [ "$at" = now ]; then
        seen=$(date -u +%FT%TZ)
        "$BIN" test::server --exact > "$log" 2>&1; rc=$?
      else
        if [ "$at" = +0 ]; then ft="+0"; else ft="@$at"; fi
        seen=$(LD_PRELOAD=$FT FAKETIME="$ft" DONT_FAKE_MONOTONIC=1 TZ=UTC date -u +%FT%TZ)
        LD_PRELOAD=$FT FAKETIME="$ft" DONT_FAKE_MONOTONIC=1 TZ=UTC "$BIN" test::server --exact > "$log" 2>&1; rc=$?
      fi
      if [ $rc = 0 ] && grep -q '^test test::server ... ok' "$log"; then res=pass; else res="fail(rc=$rc)"; fi
      reason=$(grep -o 'reason: "[^"]*"' "$log" | head -1)
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$cert" "$at" "$run" "$seen" "$res" "$reason" | tee -a proof-out/table.tsv
    done
  done
done
cp /tmp/present.pem tests/cert.pem
