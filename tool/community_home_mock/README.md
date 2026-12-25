# Test server for the community's section on Home

A pretend backend for trying `BRAND_FEATURE_COMMUNITY_HOME` while the real space has no practice. It has two made-up people, two sample practices and generated sounds, all in memory. **For local testing only. Never put it online.**

```sh
python3 tool/community_home_mock/server.py
fvm flutter build web -t tool/community_home_mock/main_mock.dart -o build/web_mock \
  --dart-define-from-file=brand/palpungacademy/brand.json --no-web-resources-cdn
python3 -m http.server 8092 --bind 127.0.0.1 -d build/web_mock
```

Then open http://localhost:8092 and sign in with an email. The password is `practice`.

| Email | Who |
|---|---|
| `admin@example.com` | A member: sees today's practice |
| `visitor@example.com` | Not in the community yet: sees "Ask to join" |

The rest of Home has no sample content, so its sections stay empty or say they could not load. Restarting the server forgets progress.
