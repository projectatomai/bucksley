# Contributing to Bucksley

Volunteer contributions are welcome. A small bug fix, accessibility improvement, test, or documentation update is a good first contribution.

1. [Sign in to Branchwell and make a push key](https://branchwell.ai/how-to-contribute), clone `https://branchwell.ai/bucksley/app.git`, and create a branch for your change (`git switch -c your-idea`).
2. Make one focused change and run the relevant checks below. Use sample data. Never include secrets, private records, signing credentials, or files you don’t have permission to share.
3. Push your branch with `git push -u origin your-idea`. Branchwell checks every push and people [vote on it](https://branchwell.ai/bucksley/app). In your commit message, explain what changed, why, and how you tested it. Mention anything you couldn’t test and link screenshots if they clarify a UI change.

## Local checks

See the [README build instructions](README.md#build-it-yourself). Run `swift test` from the root for BucksleyKit. Use `xcodegen generate` and open `Bucksley.xcodeproj` for UI changes. Use synthetic financial records only.

Prefer testing, design, or documentation help without pushing code? See the [volunteer app-support roles](https://jobley.ai/volunteer/#app-support) or [Project ATOM’s open-source app directory](https://projectatom.ai/apps#open-source).
