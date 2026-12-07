# Rails Application Template
# https://github.com/kaochenlong/rails-template8
#
# 一次性使用（不用 clone）：
#   rails new myapp -d postgresql --skip-javascript --skip-hotwire --skip-ci \
#     -m https://raw.githubusercontent.com/kaochenlong/rails-template8/main/template.rb
#
# 設成預設（之後 rails new myapp 一行搞定）：
#   mkdir -p ~/.config/rails
#   curl -o ~/.config/rails/railsrc https://raw.githubusercontent.com/kaochenlong/rails-template8/main/railsrc
#
# 內容：PostgreSQL / pnpm + Vite + Tailwind v4 / Turbo（morph 換頁）+ Alpine.js（無 Stimulus）/
#       RSpec + FactoryBot + Faker + parallel_tests + Bullet / pages#home 首頁 /
#       ViewComponent（三檔同層、ApplicationComponent）/ pagy / annotaterb / rubocop-rspec /
#       pre-commit + bin/ci（含 bundler-audit 與 pnpm audit）/ letter_opener / Dockerfile 內建 Node build stage /
#       AGENTS.md + CLAUDE.md / tw locale + Taipei timezone

# ----------------------------------------------------------------------------
# 前置檢查
# ----------------------------------------------------------------------------
# 錨點式修改用 insert_into_file! / gsub_file!：Rails 改版後找不到插入位置就停下來，
# 不產出缺一段設定的應用程式。insert_into_file! 從 Thor 1.5 才有
unless respond_to?(:insert_into_file!)
  abort "template 前置檢查失敗：需要 Thor 1.5 以上（目前是 #{Gem.loaded_specs["thor"]&.version || "未知版本"}），請先執行 gem update thor"
end

# 前端全部走 pnpm，Dockerfile 的 NODE_VERSION 與 PNPM_VERSION 也取自本機：缺工具就在這裡停，
# 不要等到 after_bundle 的 pnpm add 才失敗
{
  "node" => "請先安裝 Node（例如 mise use -g node@lts）",
  "pnpm" => "請先安裝 pnpm（例如 mise use -g pnpm@latest）"
}.each do |tool, hint|
  found = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |dir|
    path = File.join(dir, tool)
    File.file?(path) && File.executable?(path)
  end
  abort "template 前置檢查失敗：找不到 #{tool}，#{hint}" unless found
end

# pnpm-workspace.yaml 的寫法（放行 install script 用 allowBuilds）與供應鏈安全預設都以 pnpm 11 為準，
# 本機的 pnpm 版本也會寫進 Dockerfile
pnpm_version = IO.popen(["pnpm", "--version"], &:read).strip
unless $?.success? && pnpm_version.match?(/\A\d+\.\d+\.\d+\z/)
  abort "template 前置檢查失敗：無法取得 pnpm 版本（pnpm --version 的輸出：#{pnpm_version.inspect}）"
end
if Gem::Version.new(pnpm_version) < Gem::Version.new("11")
  abort "template 前置檢查失敗：需要 pnpm 11 以上（目前是 #{pnpm_version}），請先升級（例如 pnpm self-update）"
end

if Gem::Version.new(Rails::VERSION::STRING) < Gem::Version.new("8.1")
  say "這份 template 以 Rails 8.1 為基準，目前是 #{Rails::VERSION::STRING}，部分步驟可能不適用", :yellow
end

unless options[:skip_javascript]
  say "提醒：建議加上 --skip-javascript（本 template 用 Vite 處理 JS/CSS，不用 importmap/jsbundling）", :yellow
end

unless options[:skip_hotwire]
  say "提醒：建議加上 --skip-hotwire（本 template 用 Alpine.js 取代 Stimulus，Turbo 會自行補回）", :yellow
end

unless options[:database] == "postgresql"
  say "提醒：database 不是 postgresql（目前是 #{options[:database]}），跳過 database.yml 連線設定", :yellow
end

# ----------------------------------------------------------------------------
# Gemfile
# ----------------------------------------------------------------------------
gem "turbo-rails" if options[:skip_hotwire]
# 有鎖版本的 gem 都依賴特定大版本的 API，下限取驗證過的版本，同時避開已知漏洞。
# view_component：config.view_component.previews.paths 是 4.0 起的寫法；4.12.0 以前有 around_render 的 HTML-safety bypass（GHSA-97jw-64cj-jc58）
gem "view_component", "~> 4.21"
# pagy：Pagy::OPTIONS、Pagy::Method 是 43.x 的 API；43.5.6 以前 locale 選項沒驗證就拿來組檔案路徑（GHSA-2xmw-f8j8-wfxc）
gem "pagy", "~> 43.8"
gem "rails-i18n"

gem_group :development, :test do
  gem "rspec-rails"
  gem "factory_bot_rails"
  gem "faker"
  gem "rubocop-rspec", require: false
  gem "bullet"
end

gem_group :development do
  gem "annotaterb"
  gem "letter_opener"
end

# lib/tasks/parallel_tests.rake 依賴 gem 的 parallel:create / parallel:load_schema 這些 task 名稱，鎖大版本
gem_group :test do
  gem "parallel_tests", "~> 5.9"
end

# ----------------------------------------------------------------------------
# config/application.rb：timezone / i18n / generators / ViewComponent
# ----------------------------------------------------------------------------
environment <<~RUBY
  config.time_zone = "Taipei"

  config.i18n.available_locales = [ :tw, :"zh-TW", :en ]
  config.i18n.default_locale = :tw
  config.i18n.fallbacks = [ :"zh-TW", :en ]

  config.generators do |g|
    g.helper false
    g.assets false
    g.test_framework :rspec, fixture: false
    g.fixture_replacement :factory_bot, dir: "spec/factories"
  end

  config.view_component.previews.paths << Rails.root.join("spec/components/previews").to_s
RUBY

# ViewComponent：不開 generate.sidecar，generator 產出的 .rb、.html.erb（加 --locale 時還有 .yml）放同一層。
# ApplicationComponent 存在時 generator 會讓新元件繼承它，之後要加共用方法不必回頭改每個元件
create_file "app/components/application_component.rb", <<~RUBY
  class ApplicationComponent < ViewComponent::Base
  end
RUBY

# production.rb 預設的 fallbacks = true 會蓋掉上面的設定，改成一致的 fallback 鏈
gsub_file! "config/environments/production.rb",
  "config.i18n.fallbacks = true",
  %(config.i18n.fallbacks = [ :"zh-TW", :en ])

# development 與 test 缺翻譯直接 raise（Rails 產生時是註解掉的）：自訂了 tw locale，缺的 key 要當場看得到
%w[development test].each do |env|
  gsub_file! "config/environments/#{env}.rb",
    "# config.i18n.raise_on_missing_translations = true",
    "config.i18n.raise_on_missing_translations = true"
end

# 本機寄的信在瀏覽器開一個分頁（也存在 tmp/letter_opener/）。Rails 預設走 SMTP，
# 又設了 raise_delivery_errors = false，本機寄信失敗時什麼訊息都沒有
insert_into_file! "config/environments/development.rb",
  "  config.action_mailer.delivery_method = :letter_opener\n",
  after: "  config.action_mailer.raise_delivery_errors = false\n"

# Rails 預設把出錯的欄位包進 <div class="field_with_errors">，那層 div 會打亂 Tailwind 的 flex／grid 排版。
# 欄位原樣輸出，錯誤怎麼呈現交給應用程式自己的元件
create_file "config/initializers/form_errors.rb", <<~RUBY
  ActiveSupport.on_load(:action_view) do
    self.field_error_proc = ->(html_tag, _instance) { html_tag }
  end
RUBY

# bin/rails stats 預設不看 app/components 與 app/frontend：元件不算程式碼、component spec 卻算測試，
# Code to Test Ratio 會失真。stats 指令會先載入 Rails::CodeStatistics 再啟動 app，平常開機時不存在
create_file "config/initializers/code_statistics.rb", <<~RUBY
  if defined?(Rails::CodeStatistics)
    Rails::CodeStatistics.register_directory("Components", "app/components")
    Rails::CodeStatistics.register_directory("JavaScript", "app/frontend")
  end
RUBY

# ----------------------------------------------------------------------------
# Bullet：N+1 在 test 讓測試失敗，在 development 只記錄
# ----------------------------------------------------------------------------
insert_into_file! "config/environments/test.rb", <<~RUBY.indent(2), before: /^end\n\z/

  # N+1 讓 request 與 system spec 直接失敗：沒有雲端 CI，測試是唯一擋得住的地方。
  # Bullet.raise 是全域開關，不能只套在 N+1 上，誤報多的兩種偵測只能整個關掉
  config.after_initialize do
    Bullet.enable = true
    Bullet.raise = true
    Bullet.unused_eager_loading_enable = false
    Bullet.counter_cache_enable = false
  end
RUBY

insert_into_file! "config/environments/development.rb", <<~RUBY.indent(2), before: /^end\n\z/

  # N+1 只記錄不擋請求（log/bullet.log 與 Rails log）。
  # 不開 add_footer：它塞進 HTML 尾端的內容會跟 Turbo Stream 回應衝突
  config.after_initialize do
    Bullet.enable = true
    Bullet.bullet_logger = true
    Bullet.rails_logger = true
  end
RUBY

# ----------------------------------------------------------------------------
# database.yml：本機 PG 走 TCP（Docker），ENV 可覆寫
# ----------------------------------------------------------------------------
if options[:database] == "postgresql"
  # 用 JSON 字串保留 #、冒號和純數字帳密，避免被 YAML 當成註解、結構或數值。
  db_overrides = <<-YAML
  host: <%= ENV.fetch("DB_HOST", "localhost").to_json %>
  port: <%= ENV.fetch("DB_PORT", 5432) %>
  username: <%= ENV.fetch("DB_USERNAME", "postgres").to_json %>
  password: <%= ENV.fetch("DB_PASSWORD", "postgres").to_json %>
  YAML

  # force: true — Thor 會因 development 段已插入相同內容而跳過 test 段的插入
  insert_into_file! "config/database.yml", db_overrides,
    after: /^development:\n  <<: \*default\n  database: #{app_name}_development\n/, force: true

  insert_into_file! "config/database.yml", db_overrides,
    after: /^test:\n  <<: \*default\n  database: #{app_name}_test\n/, force: true

  # 必須在上面插入連線覆寫之後：那一步的錨點是改名前的 database 行
  gsub_file! "config/database.yml",
    /^(test:\n  <<: \*default\n)(  database: #{app_name}_test)\n/,
    "\\1  # parallel_tests 的每個 worker 各用一個資料庫：第一個沿用 #{app_name}_test，其餘接上 2、3⋯\n\\2<%= ENV[\"TEST_ENV_NUMBER\"] %>\n"
end

# ----------------------------------------------------------------------------
# pagy（43.x：Pagy::OPTIONS + Pagy::Method）
# ----------------------------------------------------------------------------
create_file "config/initializers/pagy.rb", <<~RUBY
  Pagy::OPTIONS[:limit] = 20
  Pagy::OPTIONS[:max_limit] = 100
  Pagy::OPTIONS.freeze
RUBY

inject_into_class "app/controllers/application_controller.rb", "ApplicationController",
  "  include Pagy::Method\n\n"

# ----------------------------------------------------------------------------
# locale：自訂翻譯放 tw:，標準翻譯由 rails-i18n 的 zh-TW 經 fallback 提供
# ----------------------------------------------------------------------------
create_file "config/locales/tw.yml", <<~YAML
  tw:
    hello: "你好，世界"
YAML

# ----------------------------------------------------------------------------
# RuboCop：omakase + rubocop-rspec
# ----------------------------------------------------------------------------
append_to_file ".rubocop.yml", <<~YAML

  plugins:
    - rubocop-rspec

  AllCops:
    NewCops: enable
YAML

# ----------------------------------------------------------------------------
# pre-commit：沒有雲端 CI，commit 時先擋一輪 lint 與安全掃描（bin/setup 會裝 hooks）
# ----------------------------------------------------------------------------
create_file ".pre-commit-config.yaml", <<~YAML
  repos:
    - repo: https://github.com/pre-commit/pre-commit-hooks
      rev: v6.0.0
      hooks:
        - id: trailing-whitespace
        # 只接受單一 YAML document：package.json 鎖了 pnpm 版本時 pnpm-lock.yaml 會變成兩個 document，
        # GitHub 的 dependency graph 讀不到那種格式，Dependabot 就不會發前端套件的安全警示
        - id: check-yaml
        - id: check-added-large-files

    - repo: local
      hooks:
        - id: rubocop
          name: RuboCop
          entry: bin/rubocop
          language: system
          files: \\.rb$
          # --force-exclusion：pre-commit 明確傳檔名時，RuboCop 才會尊重 .rubocop.yml 的 Exclude（例如 db/schema.rb）
          args: [--autocorrect, --force-exclusion]

        - id: rubocop-check
          name: RuboCop Check
          entry: bin/rubocop
          language: system
          files: \\.rb$
          args: [--force-exclusion]

        - id: brakeman
          name: Brakeman Security Scan
          entry: bin/brakeman
          language: system
          files: \\.rb$
          args: [--no-pager, --quiet]
          pass_filenames: false

        - id: bundler-audit
          name: Bundler Audit (CVE Check)
          entry: bin/bundler-audit check --update
          language: system
          files: Gemfile\\.lock$
          pass_filenames: false

        - id: pnpm-audit
          name: pnpm Audit (GHSA Check)
          entry: pnpm audit
          language: system
          files: pnpm-lock\\.yaml$
          pass_filenames: false
YAML

# ----------------------------------------------------------------------------
# CI：不用（railsrc 已帶 --skip-ci；這裡防護手動執行沒帶 flag 的情況——
# 原生 ci.yml 跑 minitest，test/ 已移除後一個測試都沒跑也會回報成功，留著只會誤導）
# ----------------------------------------------------------------------------
remove_file ".github/workflows/ci.yml"

# --skip-ci 不會略過 bin/ci 與 config/ci.rb，而 Rails 產生的版本跑的是 bin/rails test：
# test/ 已移除，minitest 沒有任何測試時直接回報成功，等於假綠燈。改成完整跑一輪 RSpec
create_file "config/ci.rb", <<~RUBY, force: true
  # Run using bin/ci
  #
  # 本機的完整檢查：commit 時的快速檢查交給 pre-commit，這裡跑全部的 lint、安全掃描與測試

  CI.run do
    step "Setup", "bin/setup --skip-server"

    step "Style: Ruby", "bin/rubocop"

    # 兩個 audit 都查最新的漏洞資料：bundler-audit 不加 --update 會沿用本機舊的 advisory 資料庫，
    # pnpm audit 每次都直接查 npm registry
    step "Security: Gem audit", "bin/bundler-audit check --update"
    step "Security: JavaScript audit", "pnpm audit"
    step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"

    step "Tests: RSpec", "bin/rails parallel:spec"
    step "Tests: Seeds", "env RAILS_ENV=test bin/rails db:seed:replant"
  end
RUBY

# ----------------------------------------------------------------------------
# Dockerfile：--skip-javascript 產生的版本沒有 Node，assets:precompile 觸發的
# pnpm build 會失敗。build stage 從 node 官方映像檔取得 Node 與 npm，再用 npm 裝 pnpm，編譯完就丟掉
# （Node 26 起的官方映像檔不再內建 Yarn 與 corepack，套件管理工具一律自己裝）
# ----------------------------------------------------------------------------
node_version = IO.popen(["node", "--version"], &:read).strip.delete_prefix("v")
unless node_version.match?(/\A\d+\.\d+\.\d+\z/)
  abort "template 前置檢查失敗：無法解析 node --version 的輸出（#{node_version}）"
end

insert_into_file! "Dockerfile", "ARG NODE_VERSION=#{node_version}\nARG PNPM_VERSION=#{pnpm_version}\n",
  after: /^ARG RUBY_VERSION=.*\n/

insert_into_file! "Dockerfile", <<~DOCKERFILE, before: "# Throw-away build stage to reduce size of final image\n"
  # Node 只在 build stage 用來編譯 Vite 資產，最終映像檔不含 Node
  FROM docker.io/library/node:${NODE_VERSION}-slim AS node

DOCKERFILE

insert_into_file! "Dockerfile", <<~DOCKERFILE, after: "FROM base AS build\n"

  # node 映像檔的 node 與 npm 都裝在 /usr/local
  COPY --from=node /usr/local /usr/local
DOCKERFILE

insert_into_file! "Dockerfile", <<~DOCKERFILE, after: "bundle exec bootsnap precompile -j 1 --gemfile\n"

  # pnpm 版本取自產生專案時的本機 pnpm，不寫在 package.json（原因見 AGENTS.md）。
  # 先裝 pnpm 再複製 package.json，pnpm 這一層不會因為前端套件變動而重做
  ARG PNPM_VERSION
  RUN npm install -g pnpm@${PNPM_VERSION}

  # 前端套件獨立一層：只有 package.json、pnpm-lock.yaml 或 pnpm-workspace.yaml 變動時才重裝。
  # pnpm-workspace.yaml 一起複製，build 時套用的供應鏈政策才會跟本機相同
  COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
  RUN pnpm install --frozen-lockfile
DOCKERFILE

insert_into_file! "Dockerfile", "RUN rm -rf node_modules\n",
  after: "RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile\n"

# ----------------------------------------------------------------------------
# 給 AI 開發工具讀的專案說明：AGENTS.md 是唯一來源，CLAUDE.md 只匯入它
# （Claude Code 只讀 CLAUDE.md，官方建議用 @AGENTS.md 匯入，兩種工具才讀到同一份）
# ----------------------------------------------------------------------------
create_file "AGENTS.md", <<~MARKDOWN
  # #{app_name}

  ## 技術棧

  - Rails 8.1、PostgreSQL
  - 前端：Vite + Tailwind CSS v4、Turbo + Alpine.js（沒有 Stimulus），套件用 pnpm 管理
  - View：ViewComponent；分頁：pagy
  - 測試：RSpec + FactoryBot（沒有 minitest）

  ## 常用指令

  - `bin/setup`：安裝 gem 與前端套件、安裝 git hooks（pre-commit）、準備開發與測試資料庫（含平行測試用的資料庫）
  - `bin/dev`：啟動 Rails server 與 Vite dev server
  - `bundle exec rspec <spec path[:line]>`：用單一 process 跑指定的 spec
  - `bin/rails parallel:spec`：平行跑整套測試
  - `bin/ci`：完整檢查（RuboCop、bundler-audit、pnpm audit、Brakeman、平行 RSpec、seeds）
  - `bin/rubocop`：style 檢查；`bin/brakeman`：安全掃描；`pnpm audit`：前端套件的已知漏洞

  ## 慣例

  - spec 要自己標 `type:`（例如 `type: :request`）：`spec/rails_helper.rb` 沒有開 `infer_spec_type_from_file_location!`，放在哪個目錄都不會自動推斷
  - system spec 預設用 rack_test；標了 `:js`（等同 `js: true`）才開 headless Chrome
  - ViewComponent 的 `.rb`、`.html.erb` 與選用的 `.yml` 放在同一層，用 `bin/rails g view_component:component` 產生就是這個結構；元件自己用的文案，用 `--locale` 產生同層的 `.yml`
  - 交付前，對這次新增或修改的檔案跑 `bin/rubocop <檔案…>`
  - `RSpec/ExampleLength` 上限 5 行（rubocop-rspec 的預設值）
  - pre-commit 只檢查這次要 commit 的檔案；RuboCop 自動修正改到檔案時，該次 commit 會失敗，重新 `git add` 再 commit 即可
  - model 的 schema 註解由 annotaterb 維護，跑完 migration 會自動更新
  - test 環境的 Bullet 發現 N+1 查詢會讓 request spec 與 system spec 失敗；development 只寫進 `log/bullet.log`
  - 前端套件一律用 pnpm（`pnpm add`），不要用 npm 或 yarn。`pnpm-workspace.yaml` 規定只裝發布滿 1 天的版本、依賴套件的 install script 預設不執行、發布可信度比之前版本低的版本拒裝（trustPolicy）。套件真的需要 install script 時，在同一個檔案的 `allowBuilds` 放行；確認 trust downgrade 是誤判時，在 `trustPolicyExclude` 列出「套件@版本」，不要把 trustPolicy 整個關掉
  - 不要在 `package.json` 加 `packageManager` 或 `devEngines` 鎖 pnpm 版本：加了之後 `pnpm-lock.yaml` 會變成兩個 YAML document，GitHub 的 dependency graph 讀不到，Dependabot 就不會發前端套件的安全警示（pre-commit 的 check-yaml 會擋下這種 lockfile）
  - Tailwind 只掃 `app/frontend/stylesheets/application.css` 裡 `@source` 列出的目錄；在其他目錄寫 Tailwind class，要在那裡加一行 `@source`
MARKDOWN

create_file "CLAUDE.md", "@AGENTS.md\n"

# ----------------------------------------------------------------------------
# after_bundle：esbuild / tailwind / solid 內建安裝跑完後才執行
# 所有 generate / rails_command 都得在這裡（gem 已裝、railtie 已生效）
# ----------------------------------------------------------------------------
after_bundle do
  # -- Vite（純 Vite backend integration，不靠 vite_rails gem）-----------------
  # 自己建 package.json + 裝 local vite；前端一律走 pnpm，不碰 bundle exec vite。
  # 不寫 packageManager／devEngines 鎖 pnpm 版本：寫了 pnpm-lock.yaml 會變成兩個 YAML document，
  # GitHub 的 dependency graph 讀不到，Dependabot 就不會發前端套件的安全警示
  create_file "package.json", <<~JSON, force: true
    {
      "name": "#{app_name}",
      "private": true,
      "type": "module",
      "scripts": {
        "dev": "vite",
        "build": "vite build"
      }
    }
  JSON

  # 要在 pnpm add 之前建立，安裝時就套用這份政策
  create_file "pnpm-workspace.yaml", <<~YAML
    # 供應鏈政策。前三項是 pnpm 11 起的預設值，寫出來讓政策不隨 pnpm 版本變動；trustPolicy 預設關閉，這裡另外打開

    # 只裝發布滿 1440 分鐘（1 天）的版本。明確設定時，範圍內找不到夠舊的版本會直接失敗，不會退回去裝更新的版本；
    # 急需的修正版用 pnpm audit --fix，會把修正版加進 minimumReleaseAgeExclude
    minimumReleaseAge: 1440

    # 依賴套件的 install script 預設不執行，沒在 allowBuilds 放行的套件會讓安裝失敗
    strictDepBuilds: true

    # 間接依賴不能來自 git repository 或 tarball 網址
    blockExoticSubdeps: true

    # 某個版本的發布可信度比更早發布的版本低（例如之前都由 trusted publisher 發布或附 provenance，這一版卻沒有），
    # 就當成帳號可能被盜而拒裝，錯誤訊息是 High-risk trust downgrade。確認是誤判時，在 trustPolicyExclude 列出「套件@版本」
    trustPolicy: no-downgrade
  YAML

  # 鎖大版本：vite.config.ts、application.css 與 entrypoint 的寫法依賴這幾個大版本的 API
  run "pnpm add @hotwired/turbo-rails@^8 alpinejs@^3 alpine-turbo-drive-adapter@^2"
  run "pnpm add -D vite@^8 @tailwindcss/vite@^4 tailwindcss@^4 vite-plugin-full-reload@^1"

  # web 固定 3000；vite 用 pnpm dev（走專案 node_modules 的 local vite，避開全域 vite）
  create_file "Procfile.dev", <<~PROCFILE, force: true
    web: bin/rails server -p 3000
    vite: pnpm dev
  PROCFILE

  # Vite 官方 backend integration：產 manifest、指定 entry、設 dev server 的 origin/CORS
  create_file "vite.config.ts", <<~TS, force: true
    import { defineConfig } from "vite"
    import tailwindcss from "@tailwindcss/vite"
    import FullReload from "vite-plugin-full-reload"

    export default defineConfig({
      plugins: [
        tailwindcss(),
        FullReload(["config/routes.rb", "app/views/**/*", "app/components/**/*"]),
      ],
      base: "/vite/",
      // Rails 自己管 public/；關掉 vite publicDir，否則 outDir 在 public/ 內會把 Rails 靜態檔複製進去
      publicDir: false,
      build: {
        manifest: true,
        outDir: "public/vite",
        emptyOutDir: true,
        rolldownOptions: { input: "app/frontend/entrypoints/application.js" },
      },
      server: {
        // localhost 與 127.0.0.1 都要放行：只放一個的話，用另一個網址開發時 module script
        // 會被 CORS 擋掉，Alpine 沒啟動，看起來像功能壞了而不是資產沒載到
        cors: { origin: ["http://localhost:3000", "http://127.0.0.1:3000"] },
        origin: "http://localhost:5173",
      },
    })
  TS

  create_file "app/frontend/entrypoints/application.js", <<~JS, force: true
    import "@hotwired/turbo-rails"

    import "alpine-turbo-drive-adapter"
    import Alpine from "alpinejs"

    import "../stylesheets/application.css"

    window.Alpine = Alpine
    Alpine.start()
  JS

  # Tailwind v4：關掉自動偵測，掃描範圍只看 @source（原因寫在產生出來的 CSS 註解）
  create_file "app/frontend/stylesheets/application.css", <<~CSS
    /* source(none) 關掉自動偵測，只掃下面 @source 列出的目錄。自動偵測靠 .gitignore 排除檔案，
       但 Docker build 時沒有 .gitignore（.dockerignore 把它排除了），會連 tmp/ 裡 bootsnap 的編譯快取一起掃，
       正式環境的 CSS 就多出本機沒有的 class。在其他目錄寫 Tailwind class 時，在這裡加一行 @source */
    @import "tailwindcss" source(none);

    @source "../../views";
    @source "../../components";
    @source "../../helpers";
    @source "../../frontend";
    @source "../../../spec/components/previews"; /* ViewComponent preview 自己的 markup */

    /* Alpine 接手前先藏住 x-cloak 的元素（Alpine 官方寫法）。不放進 @layer：一般的 Tailwind utilities 蓋不過它 */
    [x-cloak] { display: none !important; }

    /* pages#home 可愛火車主題：字體 / 色 / 動畫（給 home 的 Tailwind utilities）*/
    @theme {
      --font-fredoka: "Fredoka", sans-serif;
      --font-baloo: "Baloo 2", sans-serif;

      --color-railsred: #E02B2B;
      --color-railsdeep: #C81E1E;

      --animate-bob: bob 3.2s ease-in-out infinite;
      --animate-chug: chug 0.5s ease-in-out infinite;
      --animate-spin360: spin360 1.6s linear infinite;
      --animate-smoke: smoke 2.4s ease-out infinite;
      --animate-drift: drift 9s ease-in-out infinite alternate;
      --animate-drift-r: driftR 11s ease-in-out infinite alternate;
      --animate-blink: blink 4.5s ease-in-out infinite;
      --animate-tracks: tracks 0.6s linear infinite;
      --animate-twinkle: twinkle 2.6s ease-in-out infinite;

      @keyframes bob { 0%, 100% { transform: translateY(0); } 50% { transform: translateY(-8px); } }
      @keyframes chug { 0%, 100% { transform: translateY(0) rotate(-0.6deg); } 50% { transform: translateY(-4px) rotate(0.6deg); } }
      @keyframes spin360 { to { transform: rotate(360deg); } }
      @keyframes smoke { 0% { transform: translateY(0) scale(0.6); opacity: 0; } 15% { opacity: 0.85; } 100% { transform: translateY(-70px) scale(1.6); opacity: 0; } }
      @keyframes drift { 0% { transform: translateX(0); } 100% { transform: translateX(40px); } }
      @keyframes driftR { 0% { transform: translateX(0); } 100% { transform: translateX(-32px); } }
      @keyframes blink { 0%, 92%, 100% { transform: scaleY(1); } 96% { transform: scaleY(0.1); } }
      @keyframes tracks { 0% { background-position: 0 0; } 100% { background-position: -44px 0; } }
      @keyframes twinkle { 0%, 100% { transform: scale(1); opacity: 0.9; } 50% { transform: scale(1.35); opacity: 0.35; } }
    }

    /* home 入場（.pop）與動畫錯開（.ad-* = animation-delay；刻意不叫 delay-* 以免撞 Tailwind 的 transition delay-*）*/
    .pop { animation: popin 0.6s cubic-bezier(0.34, 1.56, 0.64, 1) both; }
    .ad-1 { animation-delay: 0.4s; }
    .ad-2 { animation-delay: 0.8s; }
    .ad-3 { animation-delay: 1.2s; }
    @keyframes popin { 0% { transform: translateY(14px); opacity: 0; } 100% { transform: translateY(0); opacity: 1; } }
  CSS

  # Rails 端讀 Vite manifest 的 helper（純 Vite 沒有 vite_ruby 的 vite_*_tag）
  create_file "app/helpers/vite_helper.rb", <<~RUBY
    module ViteHelper
      DEV_SERVER = "http://localhost:5173".freeze
      BASE       = "/vite".freeze # 要跟 vite.config.ts 的 base 一致
      ENTRYPOINT = "app/frontend/entrypoints/application.js".freeze
      STYLESHEET = "app/frontend/stylesheets/application.css".freeze
      MANIFEST   = "public/vite/.vite/manifest.json".freeze

      # 部署後資產網址一變，Turbo 看到追蹤的標籤不同就整頁重載；
      # 少了它，新版 entry 會被併進舊的 <head>，Turbo 與 Alpine 各跑兩份
      TRACKED = { data: { turbo_track: "reload" } }.freeze

      # layout <head> 呼叫：<%= vite_assets %>
      def vite_assets(entry = ENTRYPOINT)
        if Rails.env.development?
          safe_join([
            # CSS 由 entry import 注入要等 module script 跑完，第一次繪製會沒有樣式；
            # 先放一條 <link>，dev server 看到 Accept: text/css 會直接回 CSS
            stylesheet_link("\#{DEV_SERVER}\#{BASE}/\#{STYLESHEET}"),
            module_script("\#{DEV_SERVER}\#{BASE}/@vite/client"),
            module_script("\#{DEV_SERVER}\#{BASE}/\#{entry}")
          ])
        else
          chunk = vite_manifest.fetch(entry)
          safe_join(vite_css_tags(entry) + [ module_script("\#{BASE}/\#{chunk["file"]}") ])
        end
      end

      private

      # shared chunk 的 CSS 不在 entry 自己的 css 欄位，要沿 imports 遞迴收集
      def vite_css_tags(entry, seen = Set.new)
        return [] unless seen.add?(entry)
        chunk = vite_manifest[entry] or return []
        tags = Array(chunk["css"]).map { |f| stylesheet_link("\#{BASE}/\#{f}") }
        Array(chunk["imports"]).each { |imp| tags.concat(vite_css_tags(imp, seen)) }
        tags
      end

      def vite_manifest
        @vite_manifest ||= JSON.parse(Rails.root.join(MANIFEST).read)
      end

      def module_script(src)
        tag.script(type: "module", src: src, **TRACKED)
      end

      def stylesheet_link(href)
        tag.link(rel: "stylesheet", href: href, **TRACKED)
      end
    end
  RUBY

  # layout：把預設的 stylesheet_link_tag 換成自寫的 vite_assets
  gsub_file! "app/views/layouts/application.html.erb",
    /<%=\s*stylesheet_link_tag :app[^%]*%>/,
    "<%= vite_assets %>"

  # 表單送出後導回同一個網址時，Turbo 8 預設整片換掉 <body>、捲動回到頂端；改成 morph 只更新有變的部分
  insert_into_file! "app/views/layouts/application.html.erb", <<~ERB.indent(4), before: "    <%= yield :head %>\n"
    <meta name="turbo-refresh-method" content="morph">
    <meta name="turbo-refresh-scroll" content="preserve">

  ERB

  # rails new 生的 bin/dev 是給 importmap/jsbundling 的；換成 foreman + Procfile.dev（force 免互動詢問）
  create_file "bin/dev", <<~SH, force: true
    #!/usr/bin/env sh

    if ! gem list foreman -i --silent; then
      echo "Installing foreman..."
      gem install foreman
    fi

    exec foreman start -f Procfile.dev "$@"
  SH
  chmod "bin/dev", 0o755

  # 部署時 assets:precompile 自動跑 vite build（vite_ruby 原本幫你做的事）
  create_file "lib/tasks/vite.rake", <<~RUBY
    namespace :vite do
      desc "Build frontend assets with Vite"
      task :build do
        sh "pnpm build"
      end
    end

    if Rake::Task.task_defined?("assets:precompile")
      Rake::Task["assets:precompile"].enhance([ "vite:build" ])
    end
  RUBY

  # build 產物與 node_modules 不進版控
  append_to_file ".gitignore", <<~TXT

    /node_modules
    /public/vite
  TXT

  # -- RSpec ------------------------------------------------------------------
  generate "rspec:install"

  uncomment_lines "spec/rails_helper.rb", /Rails\.root\.glob/

  create_file "spec/support/factory_bot.rb", <<~RUBY
    RSpec.configure do |config|
      config.include FactoryBot::Syntax::Methods
    end
  RUBY

  # 任何 render layout 的測試都會碰到 vite_assets 讀 manifest：
  # system test 一律重 build 取最新；其他測試只在 manifest 不存在時 build 一次
  create_file "spec/support/vite.rb", <<~RUBY
    RSpec.configure do |config|
      config.before(:suite) do
        # 平行 worker 同時 build 會互相覆寫 public/vite/，那一次由 bin/rails parallel:spec 在啟動 worker 前做掉。
        # 第一個 worker 的 TEST_ENV_NUMBER 是空字串，所以問的是有沒有這個變數，不是它有沒有值
        next if ENV.key?("TEST_ENV_NUMBER")

        manifest = Rails.root.join("public/vite/.vite/manifest.json")
        running_system = RSpec.configuration.files_to_run.any? { |f| f.include?("/system/") }
        system("pnpm build", exception: true) if running_system || !manifest.exist?
      end
    end
  RUBY

  create_file "spec/support/system.rb", <<~RUBY
    RSpec.configure do |config|
      config.before(:each, type: :system) do
        driven_by :rack_test
      end

      config.before(:each, :js, type: :system) do
        driven_by :selenium_chrome_headless

        # driven_by 沒有指定尺寸，前一個 example 留下的視窗大小會被沿用。
        # 視窗太小時點擊落在視窗外，症狀是按了沒反應，截圖卻看起來正常
        page.driver.browser.manage.window.resize_to(1400, 1400)
      end
    end
  RUBY

  create_file "spec/support/view_component.rb", <<~RUBY
    require "view_component/test_helpers"
    require "view_component/system_test_helpers"
    require "capybara/rspec"

    RSpec.configure do |config|
      config.include ViewComponent::TestHelpers, type: :component
      config.include ViewComponent::SystemTestHelpers, type: :component
      config.include Capybara::RSpecMatchers, type: :component
      config.include Rails.application.routes.url_helpers, type: :component
    end
  RUBY

  # request spec 用 expect(Capybara.string(response.body)).to have_css(...) 斷言 HTML
  create_file "spec/support/capybara_matchers.rb", <<~RUBY
    # 自己 require 一次：support 檔按檔名排序載入，capybara_matchers.rb 排在 view_component.rb 前面
    require "capybara/rspec"

    RSpec.configure do |config|
      config.include Capybara::RSpecMatchers, type: :request
    end
  RUBY

  create_file "spec/components/previews/.keep", ""

  # -- 平行測試（parallel_tests）-------------------------------------------------
  # parallel_rspec 用 -O 讀這個檔，語意是取代 .rspec 而不是疊加，所以 --require spec_helper 要再寫一次。
  # RuntimeLogger 記錄各檔耗時，第二次起 gem 會自動改用耗時分組
  create_file ".rspec_parallel", <<~TXT
    --require spec_helper
    --format progress
    --format ParallelTests::RSpec::RuntimeLogger
    --out tmp/parallel_runtime_rspec.log
  TXT

  create_file "lib/tasks/parallel_tests.rake", <<~RUBY
    # parallel_tests 在 test group，rake 卻跑在 development：Bundler.require 不會 require 它，
    # gem 的 task 也就不會自動載入，所以這裡自己 require。
    # bundle 排除 test group 的環境（例如部署時的 BUNDLE_WITHOUT）直接略過整個檔案，
    # 否則 docker-entrypoint 的 bin/rails db:prepare 會跟著載入失敗
    begin
      require "parallel"
      require "parallel_tests/tasks"
    rescue LoadError
      return
    end

    # 每個 worker 各開一份 Rails，跑 system spec 時還各開一個 headless Chrome，所以上限 8。要調就改這裡
    worker_count = [ Parallel.processor_count, 8 ].min.to_s

    # rake 的同名 task 會疊加 action 而不是覆寫：不先清掉，gem 的版本跑完這裡的會再跑一次
    Rake::Task["parallel:setup"].clear
    Rake::Task["parallel:spec"].clear

    namespace :parallel do
      desc "建立每個 worker 的測試資料庫並載入 schema"
      task :setup do
        Rake::Task["parallel:create"].invoke(worker_count)
        # 用 load_schema 不用 gem 的 prepare：prepare 會先從 development 資料庫 dump 回 db/schema.rb。
        # 還沒有任何 migration 的專案沒有 db/schema.rb，空資料庫就是正確狀態，不載入
        if Rails.root.join("db/schema.rb").exist?
          Rake::Task["parallel:load_schema"].invoke(worker_count)
        end
      end

      desc "drop 每個 worker 的測試資料庫後重新建立"
      task :reset do
        Rake::Task["parallel:drop"].invoke(worker_count)
        Rake::Task["parallel:setup"].invoke
      end

      desc "平行執行整套測試"
      task :spec do
        # worker 各自 build 會互相覆寫 public/vite/，在啟動 worker 之前做一次（worker 那一側見 spec/support/vite.rb）
        sh "pnpm build"
        sh "bundle exec parallel_rspec spec -n \#{worker_count}"
      end
    end
  RUBY

  # -- pages#home：root 首頁（取代 rails new 預設的 welcome 畫面）--------------
  create_file "app/controllers/pages_controller.rb", <<~RUBY
    class PagesController < ApplicationController
      def home
      end
    end
  RUBY

  create_file "app/views/pages/home.html.erb", <<~ERB
    <% content_for :head do %>
      <link rel="preconnect" href="https://fonts.googleapis.com">
      <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
      <link href="https://fonts.googleapis.com/css2?family=Fredoka:wght@400;500;600;700&family=Baloo+2:wght@500;600;700&display=swap" rel="stylesheet">
    <% end %>

    <div class="relative min-h-screen overflow-hidden bg-[#FFF6EE] font-fredoka text-[#5B4A45] antialiased selection:bg-railsred/20">
      <!-- soft sky gradient -->
      <div class="pointer-events-none absolute inset-0 bg-gradient-to-b from-[#FFF0E4] via-[#FFF6EE] to-[#FFE9DC]"></div>

      <!-- floating clouds -->
      <div class="pointer-events-none absolute inset-0">
        <div class="animate-drift absolute left-[8%] top-[14%] h-16 w-40 rounded-full bg-white/80 blur-[1px]"></div>
        <div class="animate-drift ad-2 absolute left-[6%] top-[20%] h-10 w-24 rounded-full bg-white/70 blur-[1px]"></div>
        <div class="animate-drift-r absolute right-[10%] top-[10%] h-20 w-52 rounded-full bg-white/75 blur-[1px]"></div>
        <div class="animate-drift-r ad-1 absolute right-[14%] top-[18%] h-12 w-28 rounded-full bg-white/60 blur-[1px]"></div>
        <div class="animate-drift ad-3 absolute left-[40%] top-[8%] h-12 w-32 rounded-full bg-white/55 blur-[1px]"></div>
      </div>

      <!-- twinkles -->
      <div class="pointer-events-none absolute inset-0">
        <div class="animate-twinkle absolute left-[22%] top-[30%] h-2.5 w-2.5 rotate-45 rounded-[2px] bg-[#FFC98A]"></div>
        <div class="animate-twinkle ad-1 absolute right-[24%] top-[26%] h-2 w-2 rotate-45 rounded-[2px] bg-[#FF9EB0]"></div>
        <div class="animate-twinkle ad-2 absolute right-[34%] top-[40%] h-3 w-3 rotate-45 rounded-[3px] bg-[#FFD27A]"></div>
        <div class="animate-twinkle ad-3 absolute left-[33%] top-[44%] h-2 w-2 rotate-45 rounded-[2px] bg-[#A0D8C8]"></div>
      </div>

      <main class="relative z-10 mx-auto flex min-h-screen max-w-3xl flex-col items-center justify-center px-6 py-10">

        <!-- train scene -->
        <div class="pop relative mb-2 h-[280px] w-full max-w-[460px]">

          <!-- sun -->
          <div class="absolute right-2 top-2 h-16 w-16 rounded-full bg-gradient-to-br from-[#FFE08A] to-[#FFC25C] shadow-[0_0_0_10px_rgba(255,209,122,0.25)]"></div>

          <!-- smoke puffs -->
          <div class="absolute left-[112px] top-[40px] h-6 w-6 rounded-full bg-white/90 animate-smoke"></div>
          <div class="absolute left-[112px] top-[40px] h-6 w-6 rounded-full bg-white/80 animate-smoke ad-1"></div>
          <div class="absolute left-[112px] top-[40px] h-6 w-6 rounded-full bg-white/70 animate-smoke ad-2"></div>

          <!-- the little engine (bobbing) -->
          <div class="animate-bob absolute bottom-[44px] left-1/2 -translate-x-1/2">
            <div class="animate-chug relative">

              <!-- smokestack -->
              <div class="absolute -top-7 left-[24px] h-8 w-9 rounded-t-xl rounded-b-md bg-railsdeep"></div>
              <div class="absolute -top-9 left-[20px] h-3 w-[68px] rounded-full bg-railsred"></div>

              <!-- cabin -->
              <div class="absolute -top-[34px] right-1 h-12 w-[78px] rounded-t-2xl rounded-b-md bg-railsred shadow-inner">
                <div class="absolute left-1/2 top-3 h-6 w-9 -translate-x-1/2 rounded-lg bg-[#BFE7FF] ring-2 ring-white/70"></div>
              </div>

              <!-- boiler body + face -->
              <div class="relative flex h-[92px] w-[210px] items-center rounded-[26px] bg-gradient-to-b from-railsred to-railsdeep shadow-[0_14px_0_rgba(200,30,30,0.25),0_22px_30px_rgba(224,43,43,0.35)]">
                <!-- front face panel -->
                <div class="ml-3 flex h-[68px] w-[68px] flex-col items-center justify-center rounded-full bg-white shadow-inner">
                  <div class="mb-1 flex gap-2.5">
                    <div class="animate-blink h-3 w-3 rounded-full bg-[#3B2B27] origin-center"></div>
                    <div class="animate-blink h-3 w-3 rounded-full bg-[#3B2B27] origin-center"></div>
                  </div>
                  <div class="h-2.5 w-5 rounded-b-full border-b-[3px] border-[#3B2B27]"></div>
                </div>
                <!-- cheeks -->
                <div class="absolute left-1 top-[44px] h-3 w-3 rounded-full bg-[#FF9EB0]/80"></div>
                <div class="absolute left-[64px] top-[44px] h-3 w-3 rounded-full bg-[#FF9EB0]/80"></div>

                <!-- side bands -->
                <div class="ml-auto mr-4 flex flex-col gap-2">
                  <div class="h-2.5 w-20 rounded-full bg-white/80"></div>
                  <div class="text-right font-baloo text-xl font-bold leading-none tracking-wide text-white">RAILS</div>
                  <div class="h-2.5 w-20 self-end rounded-full bg-white/40"></div>
                </div>

                <!-- headlamp -->
                <div class="absolute -left-2 top-1/2 h-7 w-4 -translate-y-1/2 rounded-l-lg bg-[#FFD27A]"></div>
              </div>

              <!-- wheels -->
              <div class="absolute -bottom-5 left-7 flex gap-9">
                <div class="animate-spin360 relative flex h-12 w-12 items-center justify-center rounded-full bg-[#3B2B27] ring-4 ring-white">
                  <div class="h-3.5 w-3.5 rounded-full bg-[#FFD27A]"></div>
                  <div class="absolute h-9 w-1 rounded bg-white/30"></div>
                  <div class="absolute h-1 w-9 rounded bg-white/30"></div>
                </div>
                <div class="animate-spin360 relative flex h-12 w-12 items-center justify-center rounded-full bg-[#3B2B27] ring-4 ring-white">
                  <div class="h-3.5 w-3.5 rounded-full bg-[#FFD27A]"></div>
                  <div class="absolute h-9 w-1 rounded bg-white/30"></div>
                  <div class="absolute h-1 w-9 rounded bg-white/30"></div>
                </div>
              </div>

            </div>
          </div>

          <!-- the rails / track -->
          <div class="absolute bottom-[26px] left-1/2 h-3 w-[420px] -translate-x-1/2 rounded-full bg-[#E9D9CE]"></div>
          <div class="animate-tracks absolute bottom-[14px] left-1/2 h-3 w-[420px] -translate-x-1/2 rounded" style="background-image: repeating-linear-gradient(90deg,#D8C3B6 0 8px,transparent 8px 44px);"></div>
        </div>

        <!-- copy -->
        <h1 class="pop text-center font-baloo text-4xl font-bold tracking-tight text-[#3B2B27] sm:text-5xl" style="animation-delay:.1s">
          Yay! You're on <span class="text-railsred">Rails</span>!
          <span class="inline-block animate-bob">🎉</span>
        </h1>
        <p class="pop mt-3 max-w-md text-center text-lg text-[#8A746C]" style="animation-delay:.2s">
          All aboard — your shiny new app is chugging along happily.
          Edit <code class="rounded-md bg-white px-2 py-0.5 font-baloo text-[15px] text-railsred shadow-sm">app/views/pages/home.html.erb</code> to begin the journey.
        </p>

        <!-- version chips -->
        <div class="pop mt-7 flex flex-wrap items-center justify-center gap-3" style="animation-delay:.3s">
          <div class="group flex items-center gap-2 rounded-full bg-white px-4 py-2 shadow-[0_6px_0_rgba(224,43,43,0.12)] ring-1 ring-railsred/10 transition hover:-translate-y-0.5">
            <span class="grid h-7 w-7 place-items-center rounded-full bg-railsred/10 text-base">🚂</span>
            <span class="text-sm text-[#A38F87]">Rails</span>
            <span class="font-baloo text-sm font-bold text-[#3B2B27]"><%= Rails.version %></span>
          </div>
          <div class="group flex items-center gap-2 rounded-full bg-white px-4 py-2 shadow-[0_6px_0_rgba(160,216,200,0.25)] ring-1 ring-[#A0D8C8]/30 transition hover:-translate-y-0.5">
            <span class="grid h-7 w-7 place-items-center rounded-full bg-[#A0D8C8]/20 text-base">📦</span>
            <span class="text-sm text-[#A38F87]">Rack</span>
            <span class="font-baloo text-sm font-bold text-[#3B2B27]"><%= Rack.release %></span>
          </div>
          <div class="group flex items-center gap-2 rounded-full bg-white px-4 py-2 shadow-[0_6px_0_rgba(255,194,92,0.22)] ring-1 ring-[#FFC25C]/30 transition hover:-translate-y-0.5">
            <span class="grid h-7 w-7 place-items-center rounded-full bg-[#FFC25C]/20 text-base">💎</span>
            <span class="text-sm text-[#A38F87]">Ruby</span>
            <span class="font-baloo text-sm font-bold text-[#3B2B27]"><%= RUBY_VERSION %></span>
          </div>
        </div>

        <p class="pop mt-5 text-center font-mono text-[11px] leading-relaxed text-[#C3B0A8]" style="animation-delay:.4s">
          <%= RUBY_DESCRIPTION %>
        </p>

      </main>
    </div>
  ERB

  route 'root "pages#home"'

  create_file "spec/requests/pages_spec.rb", <<~RUBY
    require "rails_helper"

    RSpec.describe "Pages", type: :request do
      it "GET / 回應 200" do
        get root_path
        expect(response).to have_http_status(:ok)
      end
    end
  RUBY

  # -- annotaterb --------------------------------------------------------------
  generate "annotate_rb:install"

  # -- 清掉 minitest 殘留 -------------------------------------------------------
  remove_dir "test"

  # -- bin/setup：前端套件、git hooks、平行測試資料庫 ------------------------------
  # --skip-javascript 讓 Rails 產生的 bin/setup 沒有安裝前端套件的步驟，clone 下來跑完 bin/setup 仍然起不了 bin/dev
  insert_into_file! "bin/setup", <<~RUBY.indent(2), after: %(system("bundle check") || system!("bundle install")\n)

    system! "pnpm install"

    puts "\\n== Installing git hooks =="
    pre_commit_available = system("command -v pre-commit > /dev/null 2>&1")
    if pre_commit_available && File.exist?(".git")
      system! "pre-commit install"
    elsif pre_commit_available
      # pre-commit 讀的是 git 根目錄的 .pre-commit-config.yaml：專案不在 repo 根目錄時，裝了也用不到這一份設定
      puts "Not at the root of a git repository, skipping git hooks"
    else
      puts "pre-commit not found, skipping git hooks (install it with: brew install pre-commit)"
    end
  RUBY

  insert_into_file! "bin/setup", <<~RUBY.indent(2), after: %(system! "bin/rails db:reset" if ARGV.include?("--reset")\n)
    system! "bin/rails parallel:setup"
  RUBY

  # -- 資料庫與收尾 -------------------------------------------------------------
  # 跑 clone 下來的人會跑的同一支 bin/setup：前端套件、git hooks、資料庫、平行測試資料庫
  unless run("bin/setup --skip-server", abort_on_failure: false)
    say "bin/setup 沒有跑完（例如 PostgreSQL 沒有啟動），排除原因後在專案目錄重跑 bin/setup", :red
  end

  run "bin/rubocop -a", abort_on_failure: false

  say ""
  say "完成！接下來：", :green
  say "  cd #{app_name}"
  say "  bin/dev                   # 啟動開發環境（rails server + vite dev server，含 HMR）"
  say "  bin/rails parallel:spec   # 平行跑整套測試（先 build 一次 vite）"
  say "  bin/ci                    # 完整檢查：RuboCop、bundler-audit、pnpm audit、Brakeman、平行 RSpec、seeds"
  say "  git add . && git commit   # git 自己來（有裝 pre-commit 的話，hooks 已由 bin/setup 裝好）"
end

