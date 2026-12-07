# Personal Financial — iOS

Native SwiftUI app (iPhone, iPad and Mac) to log daily expenses the moment they happen. Same login and expenses flows as the React app, through the wanaka_personal_financial backend.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodegen generate && open PersonalFinancial.xcodeproj         # then Run (⌘R) on an iPhone/iPad simulator or "My Mac"
scripts/generate-api-client.sh                                 # regenerate the API client after a backend API change
(cd Packages/PersonalFinancialKit && swift test)               # core tests
```

Backend: `~/Workspace/Wanaka/financial/personal_financial/scripts/dev-stack.sh start`. Details: `CLAUDE.md`.
