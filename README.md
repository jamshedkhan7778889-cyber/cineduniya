# CineDuniya

CineDuniya is a movie and video discovery website with a Supabase-backed catalogue and an Android wrapper build. Streaming and downloads must use content that is public domain in the target territory, owned by you, licensed under compatible Creative Commons terms, or covered by written permission.

## Project pages

- `index.html`: homepage and approved, published movie catalogue.
- `auth.html`: email/password sign-in, account creation and password reset.
- `dashboard.html`: role-aware Owner/Partner dashboard, catalogue review and submissions.
- `partner.html`: signed-in partner application form.
- `search.html`, `categories.html`, `movie-details.html`, `watch.html`, `profile.html`: discovery and viewing pages.
- `privacy.html`, `terms.html`, `contact.html`: information pages.

## Supabase setup and security

The browser configuration in `assets/js/supabase-config.js` contains the project URL and publishable browser key. It must never contain a Supabase `service_role` secret.

1. Open the Supabase project SQL Editor.
2. Run the complete, latest `supabase/schema.sql` file. Re-run it after policy/schema changes so the database matches this repository.
3. Create your own account using `auth.html`, confirm your email, then use the one-time Owner bootstrap SQL documented in `supabase/SETUP.md`.
4. Keep Row Level Security enabled. New accounts are ordinary Users; only the Owner can approve rights and publish catalogue entries or review Partner applications.

The private `cineduniya-media` bucket is not public. Uploaded files remain private and are not automatically playable by visitors. For public viewing, submit an official playback URL that you own or are licensed to stream. Do not approve a title unless its rights evidence has been checked.

## Android build

The GitHub Actions workflow `.github/workflows/build-apk.yml` packages the site pages into an Android project and builds:
- a debug APK for device testing;
- a release AAB build artifact.

Open the repository's **Actions → Build CineDuniya Android APK and AAB** workflow to see the latest run and download its artifacts. A successful build does not mean the app has been tested on a physical phone or is ready for Google Play. The debug APK is not a production-signed release; Play Store publishing requires proper signing and review.

## Hosting and deployment

The intended public website address is [https://cineduniya.netlify.app](https://cineduniya.netlify.app). A GitHub commit does not by itself prove that Netlify has deployed the latest revision; confirm the latest deploy in the Netlify dashboard and test the live pages.

## Safety notes

- Never commit or share service-role keys, passwords, email verification links, or OTP codes.
- Use only public-domain, personally owned, or properly licensed media.
- Test sign-up, sign-in, Owner/Partner permissions, uploads, catalogue approval and playback before inviting users.
