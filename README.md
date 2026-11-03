# Rails Application Template

`rails new` 一行指令，把新專案的慣用配置全部就位。

## 內含什麼

| 類別       | 配置 |
| ---------- | ---- |
| 資料庫     | PostgreSQL（development/test 走 TCP，預設 `localhost:5432` + `postgres/postgres`，可用 ENV 覆寫）；test 資料庫名稱接上 `TEST_ENV_NUMBER`，平行測試的每個 worker 各用一個 |
| 前端       | **Vite**（純 Vite backend integration，不靠 vite_rails gem；自寫 manifest helper）+ Tailwind CSS v4（官方 `@tailwindcss/vite` plugin）+ **Turbo + Alpine.js**（不裝 Stimulus，搭配 [alpine-turbo-drive-adapter](https://github.com/SimoTod/alpine-turbo-drive-adapter)）；CSS/JS 熱更新、改 view/component 自動重整（vite-plugin-full-reload）；資產標籤帶 `data-turbo-track`，部署後開著的分頁換頁時會整頁重載；開發模式先用 `<link>` 載入樣式表，第一次繪製就有樣式；dev server 同時放行 `localhost:3000` 與 `127.0.0.1:3000`；內建 `[x-cloak]` 樣式；Tailwind 只掃 `@source` 列出的目錄，本機與 Docker build 出來的 CSS 相同 |
| 前端套件   | **pnpm**：`pnpm-workspace.yaml` 明確寫出供應鏈政策（只裝發布滿 1 天的版本、依賴套件的 install script 沒放行就讓安裝失敗、間接依賴不能來自 git 或 tarball 網址、發布可信度比之前版本低的版本拒裝）；安裝時鎖大版本 |
| Turbo      | layout 啟用 Turbo 8 的 morph 換頁：表單送出後導回同一頁時只更新有變的部分，捲動位置不變 |
| 測試       | RSpec + FactoryBot + Faker + Capybara（minitest 移除；system spec 預設 rack_test，`:js` 走 headless Chrome，視窗固定 1400×1400）；request spec 可用 Capybara matcher、component spec 可用路由 helper；**parallel_tests** 平行執行；**Bullet** 在 test 讓 N+1 查詢直接失敗、在 development 只記錄 |
| 本機檢查   | **pre-commit**（commit 時跑 RuboCop、Brakeman、bundler-audit、pnpm audit、YAML 與大檔檢查）；**`bin/ci`** 依序跑 RuboCop、bundler-audit、pnpm audit、Brakeman、平行 RSpec、seeds 檢查，兩個 audit 都查最新的漏洞資料 |
| 首頁       | `pages#home` 設為 root，可愛火車風 Rails 啟動畫面（Tailwind v4 + 純 CSS 動畫、版本號動態，附 request spec）；**不含內建認證**，要的話自行 `rails g authentication` |
| View       | ViewComponent，generator 產出的 `.rb`、`.html.erb`（加 `--locale` 時多一個 `.yml`）放在同一層，新元件繼承 `ApplicationComponent`；preview 路徑在 `spec/components/previews` |
| 表單       | 出錯的欄位不再包一層 `<div class="field_with_errors">`，不會打亂 Tailwind 排版 |
| 分頁       | pagy 43.x（`ApplicationController` 已 `include Pagy::Method`，view 用 `<%== @pagy.series_nav %>`） |
| Model 註解 | annotaterb（`db:migrate` 後自動更新） |
| Lint       | rubocop-rails-omakase（Rails 預設）＋ rubocop-rspec |
| i18n       | `default_locale = :tw`、timezone `Taipei`；fallback 鏈 `tw → zh-TW → en`，rails-i18n 的標準翻譯（AR validation 訊息等）經 fallback 直接可用，自訂翻譯寫在 `config/locales/tw.yml`；development 與 test 缺翻譯直接 raise |
| 寄信       | development 用 letter_opener，寄出的信直接在瀏覽器開啟 |
| 部署       | Dockerfile 在 build stage 從 node 官方映像檔取得 Node、用 npm 裝 pnpm 來編譯 Vite 資產，最終映像檔不含 Node 與 pnpm |
| AI 工具    | `AGENTS.md`（技術棧、常用指令、慣例）＋ 只匯入它的 `CLAUDE.md` |
| Generator  | 關閉 helper / assets 自動生成；fixture 改用 factory（`spec/factories`） |

template 全程**不會**做任何 git commit（`rails new` 自帶的 `git init` 保留），也**不生成雲端 CI**（`--skip-ci`；Rails 原生的 `.github/workflows/ci.yml` 跑 minitest，跟本配置不合，不會留下）。本機的完整檢查是改寫過的 `bin/ci`，commit 時的檢查交給 pre-commit。

產生完 template 會自動跑一次 `bin/setup`：安裝前端套件、git hooks，並準備開發、測試與平行測試用的資料庫。PostgreSQL 沒啟動時會顯示提示，排除原因後在專案目錄重跑 `bin/setup` 即可。

## 前置需求

- Ruby + Rails 用現行最新版（mise 管理）：`mise use -g ruby@latest`，然後 `gem install rails`
- Thor 1.5 以上：template 修改 Rails 產生的檔案時，找不到插入位置就會停下來，這個動作需要 Thor 1.5。template 開頭會檢查，版本不夠就 `gem update thor`
- Node + pnpm 11 以上（Vite 用；前端走 `package.json` 的 scripts，`pnpm dev` / `pnpm build`）。pnpm 可以用 `mise use -g pnpm@latest` 安裝，已經有舊版的話用 `pnpm self-update` 升級；版本不到 11 時 template 開頭會停下來。Dockerfile 的 Node 與 pnpm 版本取自產生專案時的 `node --version` 與 `pnpm --version`，映像檔裡用 `pnpm install --frozen-lockfile` 安裝套件
- PostgreSQL 在 `localhost:5432`（Docker 即可），預設帳密 `postgres / postgres`
- [pre-commit](https://pre-commit.com/)：`brew install pre-commit`。沒裝的話 `bin/setup` 會略過 git hooks 並提示

## 用法

### 方法一：一行試用（什麼都不用裝）

Rails 的 `-m` 可以直接吃 URL：

```bash
rails new myapp -d postgresql --skip-javascript --skip-hotwire --skip-ci \
  -m https://raw.githubusercontent.com/kaochenlong/rails-template8/main/template.rb
```

### 方法二：設成預設（建議，一勞永逸）

把 railsrc 放到 Rails 的設定位置，之後 `rails new` 自動帶入所有參數與 template：

```bash
mkdir -p ~/.config/rails
curl -o ~/.config/rails/railsrc https://raw.githubusercontent.com/kaochenlong/rails-template8/main/railsrc

rails new myapp   # 一行搞定
```

偶爾要生一個「乾淨」的 app 時用 `rails new myapp --no-rc` 跳過 railsrc。

### 方法三：clone 下來客製

```bash
git clone https://github.com/kaochenlong/rails-template8.git ~/rails-template8
```

改完 `template.rb` 後，把 `~/.config/rails/railsrc` 裡的 `-m` 換成本機路徑（`~` 跟 `$HOME` 都會被展開）：

```
-m ~/rails-template8/template.rb
```

### 參數說明

`--skip-javascript`（JS/CSS 全交給 Vite，不裝 importmap/jsbundling）跟 `--skip-hotwire`（不裝 Stimulus，Turbo 由 template 補回）都是必要的，漏掉 template 會警告；`--skip-ci` 漏掉也沒關係，template 會把原生 ci.yml 清掉。不管有沒有帶 `--skip-ci`，Rails 都會產生 `bin/ci` 與 `config/ci.rb`，template 會把 `config/ci.rb` 改成跑 RSpec。

## 前端結構（Vite 慣例）

```
app/frontend/
├── entrypoints/application.js   # 入口：Turbo + Alpine + CSS
└── stylesheets/application.css  # Tailwind v4 入口（source(none)，@source 明確列出 views/components/helpers/frontend/previews）＋ [x-cloak] 樣式
app/helpers/vite_helper.rb       # 讀 .vite/manifest.json：dev 注入 dev server 與樣式表、prod 出指紋化 tag；標籤都帶 data-turbo-track
vite.config.ts                   # Tailwind + FullReload；manifest / base:"/vite/" / publicDir:false；CORS 放行 localhost 與 127.0.0.1
package.json                     # scripts：dev / build（前端走 pnpm；不寫 packageManager，原因見「已知注意事項」）
pnpm-workspace.yaml              # 供應鏈政策：minimumReleaseAge / strictDepBuilds / blockExoticSubdeps / trustPolicy
public/vite/                     # build 輸出：manifest + 指紋化 assets（已 gitignore）
```

開發時 `bin/dev` 起兩個 process：`bin/rails server` + `pnpm dev`（走專案 local vite）。改 CSS/JS 即時生效（HMR），改 `app/views/` 或 `app/components/` 瀏覽器自動重整。

Tailwind 關掉了自動偵測，只掃 `application.css` 裡 `@source` 列出的目錄。自動偵測靠 `.gitignore` 排除檔案，Docker build 時沒有 `.gitignore`，會連 `tmp/` 裡 bootsnap 的編譯快取一起掃，正式環境的 CSS 會多出本機沒有的 class。在其他目錄寫 Tailwind class 時，記得在 `application.css` 加一行 `@source`。

## 資料庫連線覆寫

development / test 的連線參數可用環境變數覆寫，不用改 `database.yml`：

```bash
DB_HOST=...      # 預設 localhost
DB_PORT=...      # 預設 5432
DB_USERNAME=...  # 預設 postgres
DB_PASSWORD=...  # 預設 postgres
```

test 資料庫名稱會接上 `TEST_ENV_NUMBER`：單一 process 執行與平行測試的第一個 worker 用 `<app>_test`，其餘 worker 用 `<app>_test2`、`<app>_test3`⋯。

## 生成後的日常指令

```bash
bin/setup                                            # clone 下來先跑：gem 與前端套件、git hooks、開發與測試資料庫
bin/dev                                              # 開發環境（rails + vite dev server）
bundle exec rspec spec/requests/pages_spec.rb        # 單一 process 跑指定的 spec
bin/rails parallel:spec                              # 平行跑整套測試（先 build 一次 vite）
bin/ci                                               # 完整檢查：RuboCop、bundler-audit、Brakeman、平行 RSpec、seeds
bin/rails g view_component:component Button label    # 生 ViewComponent：.rb 與 .html.erb 放同一層，另加 component spec
pnpm add <套件>                                       # 加前端套件（不要用 npm 或 yarn）
pnpm audit                                           # 檢查前端套件的已知漏洞（bin/ci 與 pre-commit 也會跑）
pnpm build                                           # 手動 build（部署時 assets:precompile 會自動觸發）
```

## 已知注意事項

- **不要在 `package.json` 鎖 pnpm 版本**：pnpm 12 的 `pnpm init` 預設會寫 `packageManager` 與 `devEngines`，但不管寫哪一個，`pnpm-lock.yaml` 都會變成兩個 YAML document。[GitHub 2026-10-20 的 changelog](https://github.blog/changelog/2025-01-09-dependabot-now-supports-npm-12-pnpm-11-and-12-and-bun-1-4/) 說明 dependency graph 目前讀不到這種 lockfile 裡的依賴，Dependabot alerts 與 security updates 都不會產生。所以 pnpm 版本只寫在 Dockerfile 的 `ARG PNPM_VERSION`，pre-commit 的 check-yaml 也會擋下兩個 document 的 lockfile。
- **冷卻期也會延後安全修正**：發布不到 1 天的版本裝不到。急需的修正版用 `pnpm audit --fix`，它會把修正版加進 `pnpm-workspace.yaml` 的 `minimumReleaseAgeExclude`。
- **trustPolicy 可能誤判**：某個版本的發布可信度比更早的版本低（例如之前都由 trusted publisher 發布或附 provenance，這一版卻沒有）時，安裝會失敗並顯示 `High-risk trust downgrade`。這正是帳號被盜時的特徵，但維護者偶爾從自己的電腦發布也會觸發。確認那個版本沒問題後，在 `pnpm-workspace.yaml` 的 `trustPolicyExclude` 列出 `套件@版本`，不要把 trustPolicy 整個關掉。
- **舊版 template 產生的專案**：Gemfile 裡的 `gem "json", "< 3"` 是為了 Rails 8.1.3.1 加的。Rails 8.1.4 已經修正 `ActiveSupport::JSON.decode` 與 json 3 的相容性，升級到 8.1.4 之後就可以拿掉；拿掉後確認帶 session cookie 的請求回 200。

## 客製建議

這是一份 opinionated 的 template（我自己每天在用的配置），fork 之後最常想改的幾個點都在 `template.rb`：

| 想改什麼          | 在哪裡 |
| ----------------- | ------ |
| locale / timezone | `environment` 區塊的 `config.i18n.*`（`:tw`）跟 `config.time_zone`（`Taipei`） |
| 資料庫預設連線    | `db_overrides` 的 `localhost:5432`、`postgres / postgres`（不 fork 也能用 `DB_HOST` / `DB_PORT` / `DB_USERNAME` / `DB_PASSWORD` 環境變數覆寫） |
| 首頁畫面          | `app/views/pages/home.html.erb`（可愛火車啟動畫面）；主題色/動畫 token 在 `app/frontend/stylesheets/application.css` 的 `@theme` |
| 分頁每頁筆數      | `config/initializers/pagy.rb` 的 `Pagy::OPTIONS[:limit]` |
| 平行測試 worker 數 | `lib/tasks/parallel_tests.rake` 的 `worker_count`（預設取 CPU 核心數與 8 的較小值） |
| 前端供應鏈政策    | `pnpm-workspace.yaml`（冷卻期長度、install script 的放行清單 `allowBuilds`、trust policy 的例外 `trustPolicyExclude`） |
| Tailwind 掃描範圍 | `app/frontend/stylesheets/application.css` 的 `@source` |
| commit 時的檢查   | `.pre-commit-config.yaml` |
| 本機完整檢查步驟  | `config/ci.rb` |
| 給 AI 工具的說明  | `AGENTS.md` 的內容（`CLAUDE.md` 只匯入它） |

刪除產生的專案時，平行測試的資料庫要一起清：先在專案目錄執行 `bin/rails parallel:drop`（清掉 `<app>_test` 與各 worker 的資料庫），再執行 `bin/rails db:drop`。

## License

[MIT](LICENSE)
