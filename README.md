# Personal Financial — iOS

Native SwiftUI app to log daily expenses the moment they happen. Same login and expenses flows as the React app, through wanaka_bff.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodegen generate && open PersonalFinancial.xcodeproj         # then Run (⌘R) on an iPhone simulator
(cd Packages/PersonalFinancialKit && swift test)               # core tests
```

Backend: `~/Workspace/react/personal_financial/scripts/dev-stack.sh start`. Details: `CLAUDE.md`.
