<p align="center">
  <img src="docs/readme/app-icon.png" alt="Bucksley app icon" width="128">
</p>

<h1 align="center">Bucksley</h1>

<p align="center"><strong>See where your money goes. Keep it on your own devices.</strong><br>A free, read-only personal finance app for Mac, with an iPhone companion.</p>

<p align="center">
  <a href="https://bucksley.ai/download/"><strong>Download for Mac</strong></a> ·
  <a href="https://bucksley.ai">bucksley.ai</a> ·
  <a href="#build-it-yourself">Build it yourself</a> ·
  <a href="LICENSE">public domain (Unlicense)</a>
</p>

<p align="center"><sub>Free · macOS 15 or later · iPhone companion on iOS 18 or later · Open source, public domain (Unlicense)</sub></p>

---

![Bucksley for Mac: net worth over three months, spending by category, budgets and recent transactions](docs/readme/mac-overview.png)

Want to help build, test, or document the app? Read the [contribution guide](CONTRIBUTING.md).

## Language: Rust first

Rust is our programming language of choice across all of our products, this one included. New apps, features, tools, services and firmware are written in Rust. Web pages may use HTML, CSS and JavaScript where a browser needs them, with Rust compiled to WebAssembly where it fits. Do not start new work in Swift or any other platform-only language.

Status: This app is written in Swift today. It is a candidate to port to Rust. Keep the working Swift code running until the port is planned; don't rewrite it piecemeal.

## Your whole picture, on your Mac

Bucksley pulls your accounts together into one calm overview: net worth over time, what you spent this month, how each budget is doing and what changed since you last looked. It is **read-only**. Bucksley never moves money, and there is no Bucksley server holding your data. Everything lives on your Mac and in your own private iCloud.

- **Connect your way.** Link banks through SimpleFIN Bridge, bring your own Plaid keys, or connect Coinbase. Nothing is routed through an account with us, because there isn't one.
- **Review in seconds.** New transactions land in an inbox. Swipe right when one looks right, or fix the category and let a rule handle it next time.
- **Budgets that tell the truth.** Rings show what is left and what went over, with a heads-up from Bucksley when a category runs hot.
- **Ask Bucksley.** Ask plain questions about your spending and get answers grounded in your own transactions.
- **Bring your agents.** A local MCP connection lets Claude Code, Codex and other agents read your finances and mark transactions, with access you control in Settings.
- **Make it yours.** Three themes, Afterhours, Evergreen and Almanac, each with light and dark looks and a matching app icon.

<table>
  <tr><th>Transactions</th><th>Budgets in light mode</th></tr>
  <tr>
    <td><img src="docs/readme/mac-transactions.png" alt="The Bucksley transactions list on Mac"></td>
    <td><img src="docs/readme/mac-budgets-light.png" alt="Bucksley budgets on Mac in the light Afterhours theme"></td>
  </tr>
</table>

## A companion for your pocket

The iPhone app is a companion to the Mac app. Your Mac does the syncing and the heavy lifting; your iPhone gets the same picture through your private iCloud, so you can review the inbox, check a budget or ask a question on the go. Changes you make on iPhone sync back to the Mac.

<table>
  <tr><th>Inbox on iPhone</th><th>Budgets on iPhone</th></tr>
  <tr>
    <td align="center"><img src="docs/readme/iphone-inbox.png" alt="The Bucksley inbox on iPhone with transactions to review" width="300"></td>
    <td align="center"><img src="docs/readme/iphone-budgets.png" alt="Bucksley budgets on iPhone" width="300"></td>
  </tr>
</table>

<sub>Screenshots use SimpleFIN's demo accounts, not anyone's real finances.</sub>

## Build it yourself

You need a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://branchwell.ai/bucksley/app.git bucksley
cd bucksley
swift test                 # BucksleyKit tests
xcodegen generate          # creates Bucksley.xcodeproj from project.yml
open Bucksley.xcodeproj
```

Run the **BucksleyMac** scheme for the Mac app or **BucksleyPhone** for iPhone. Local builds work without iCloud. For sync on real devices, set your own Apple Developer team, bundle identifiers and iCloud container in `project.yml`.

| Path | What's there |
| --- | --- |
| `Sources/BucksleyKit` | Accounts, transactions, rules, budgets, insights and the bank connectors |
| `Sources/BucksleyUI` | Shared SwiftUI views and the three themes |
| `Apps/Mac`, `Apps/iPhone` | The Mac app and the iPhone companion |
| `connect/` | A tiny Cloudflare Worker for Coinbase sign-in (it stores nothing) |
| `brand/` | App icons for every theme |

## Open source, public domain (Unlicense)

Bucksley is free, and its source is open under the [public domain (Unlicense)](LICENSE). Use it, change it, ship it, sell it. Third-party packages keep their own licenses.

[Website](https://bucksley.ai) · [Help](https://bucksley.ai/help/) · [Send feedback](https://projectatom.ai/apps?app=bucksley#feedback)

---

<p align="center"><strong>A <a href="https://projectatom.ai/">Project ATOM</a> app.</strong> Free, open source, and in the public domain (Unlicense).</p>

<p align="center">
  <a href="https://opentalon.ai">OpenTalon</a> ·
  <a href="https://inkspring.ai">Inkspring</a> ·
  <a href="https://jotley.ai">Jotley</a> ·
  <a href="https://glimmertoday.ai">Glimmer</a> ·
  <a href="https://pulsecanvas.ai">PulseCanvas</a> ·
  <a href="https://voxley.si">Voxley</a> ·
  <a href="https://textley.ai">Textley</a> ·
  <a href="https://graphley.ai">Graphley</a> ·
  <a href="https://bucksley.ai">Bucksley</a>
</p>

<p align="center"><a href="https://projectatom.ai/apps">Project ATOM apps</a> · <a href="https://projectatom.ai/apps#open-source">Open-source projects</a></p>
