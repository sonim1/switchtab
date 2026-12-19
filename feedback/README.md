# SwitchTab support email

The `switchtab-feedback` Worker owns only `POST https://switchtab.royjen.com/api/feedback`.
Cloudflare Pages continues to serve the site and downloads. The app submits the
fields shown in About > Contact Support only when the user chooses Send.

The Worker fixes the recipient to `admin@royjen.com` and uses the submitted
address as Reply-To. Treat that address and message as unverified user input.
The Worker does not store submissions or log the payload. A successful response
is HTTP 204 after the email binding returns a message ID. This confirms
provider acceptance. Inbox delivery must be verified separately.

## Verify and deploy

Run these commands from `feedback/` with the Cloudflare CLI signed in to
the account that owns `royjen.com`. The destination must be verified for
accounts restricted to verified recipients.

```sh
rtk npm ci --ignore-scripts
rtk npm test
rtk proxy node_modules/.bin/cf deploy --dry-run
rtk proxy node_modules/.bin/cf workers triggers deploy --prebuilt --dry-run
```

Review the exact HTTPS route, the EMAIL destination and the LIMITER binding.
To deploy that build, run `rtk proxy node_modules/.bin/cf deploy --prebuilt`.
A GET to the endpoint should return 405 and a JSON POST with an empty object
should return 400. Both checks leave the inbox untouched. The automated tests
use a fake email binding.
