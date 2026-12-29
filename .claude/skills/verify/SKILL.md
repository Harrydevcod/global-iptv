---
name: verify
description: "Verify a change by running the real application and trying to break it. Use before handing off any change in behavior, but not for docs-only or test-only changes."
user-invocable: true
---

Work only in a local or test environment, never in production.

1. Bring up the environment. Check what is already running first, reuse it, and never start a second copy. Install dependencies, start the services the app needs (database, cache, queue), apply migrations and seed data, then start the app. Follow the README, Makefile, Docker Compose file or package.json.
2. Use the change the way a real user would: through the UI, the API or the CLI. Then try to break it, covering each of these that applies: empty, unexpected or huge input, the same action twice, cancelling halfway. Also check that what worked before still works.
3. Report what you ran and what you saw. If something failed, fix the root cause and run everything again. If the environment does not come up, show the error. List anything you did not test. When you are done, stop only what you started, and confirm it stopped.
