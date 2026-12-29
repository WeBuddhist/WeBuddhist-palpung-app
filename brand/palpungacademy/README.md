# Palpung Academy: making an Android release

For whoever builds the app for Google Play. Brand keys are explained in [brand/README.md](../README.md).

## Once per computer

1. Get the upload key and its password from the person who keeps them. **Never commit either: this repository is public.**
2. Create `android/key.properties` (ignored by git) with `prod.storeFile`, `prod.storePassword`, `prod.keyAlias` and `prod.keyPassword`.
3. Fill in `.env.prod` (ignored by git). [.env.example](../../.env.example) lists the keys.

## Each release

1. Choose a version code higher than the last one uploaded. Google Play refuses a repeated one. The first upload file is `105`.
2. Build, replacing `106`:

   ```sh
   fvm flutter build appbundle --release --flavor prod -t lib/main_prod.dart \
     --dart-define-from-file=brand/palpungacademy/brand.json --build-number=106
   ```

3. Find the file at `build/app/outputs/bundle/prodRelease/app-prod-release.aab`.
4. Upload it in Play Console under **Internal testing**, and try it on a real phone before any wider release.

`lib/main_prod.dart` uses the live server, so testers' accounts and progress are real.

## After the first upload

Google signs the app again with its own key. Add the SHA-1 and SHA-256 of Play's **app signing key** to the Android app in Firebase, or Google sign-in fails in the Play version. Then download `google-services.json` again.

## Before the public release

- [ ] Palpung has approved the name, logo and icon
- [ ] The icon in `icon/` is no longer the template's
- [ ] At least one practice is published in the community
- [ ] The library keys are set, so texts and chants load
- [ ] Members can block another member
- [ ] The privacy policy and account deletion page name this app
- [ ] A fluent reader has checked the Tibetan wording
