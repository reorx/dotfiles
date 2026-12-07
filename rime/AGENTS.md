# Rime（鼠须管 Squirrel）配置

本机用 macOS 的鼠须管（Squirrel，`/Library/Input Methods/Squirrel.app`），方案是雾凇拼音 `rime_ice`。本目录只存放自己改过的几处配置，完整的 Rime 用户目录不在仓库里。

## 文件放在哪里

Rime 读三层，从高到低：

1. 用户目录 `~/Library/Rime/`：雾凇拼音的全部文件（方案、`cn_dicts/`、`en_dicts/`、`lua/`、`opencc/`、雾凇自带的 `squirrel.yaml` 等）。这些是 2023-12 手工复制进来的，不是 git clone，也没用东风破（plum）安装，所以没法 `git pull` 更新。
2. 共享目录 `/Library/Input Methods/Squirrel.app/Contents/SharedSupport/`：Squirrel 自带的默认文件，用户目录里有同名文件时不读这里。
3. 编译结果 `~/Library/Rime/build/`：部署后生成，Rime 运行时真正读的是这里。

本目录和用户目录的关系：

| 本目录文件 | 在 `~/Library/Rime/` 中 | 作用 |
|---|---|---|
| `default.custom.yaml` | 软链接到本目录 | 方案选单标题、`[ ] { }` 标点改成「」【】、Shift 切换中英（左 Shift 不做事，右 Shift 上屏并切换） |
| `rime_ice.custom.yaml` | 软链接到本目录 | 降低英文词条权重（`melt_eng/initial_quality`），每次部署都把 `ascii_mode` 重置为中文 |
| `squirrel.custom.yaml` | 软链接到本目录 | 候选框样式、配色方案（`reorx`、`macos_light`、`macos_dark`）、按 App 设置的选项（`app_options`） |
| `quickadd.dict.yaml` | 软链接到本目录 | 自己加词的词库，由用户目录里的 `rime_ice.dict.yaml` 通过 `import_tables` 引入；加词后重新部署 |
| `gen_emoji_symbols.py` | 不在 | 生成 `en_dicts/en_emoji.dict.yaml`（用法见文件第一行），依赖 `oyaml`。数据源是 unicode-emoji-json 的 `data-by-emoji.json`，本机目前没有这个仓库，要用时先 clone |

以下是直接在用户目录里改的、没进仓库的地方，改词库前要知道：

- `rime_ice.dict.yaml` 的 `import_tables` 末尾加了 `quickadd`。
- `melt_eng.dict.yaml` 的 `import_tables` 加了 `en_dicts/en_emoji`。
- `custom_dicts/reorx.emoji.dict.yaml`、`opencc/unicode_emoji.json` 没有被任何方案引用，`unicode_emoji.json` 要用的 `unicode_emoji.txt` 也不存在。
- `*.userdb/`（用户词频）、`user.yaml`、`installation.yaml` 是运行时数据，不要放进仓库。

## 怎么改配置

- 只改 `*.custom.yaml` 里的 `patch:`，不要直接改雾凇的 `*.schema.yaml` 或 `squirrel.yaml`，否则以后替换雾凇文件时这些改动会被覆盖。
- 新增一个 custom 文件的步骤：放进本目录，再 `ln -s "$PWD/<name>.custom.yaml" ~/Library/Rime/`。
- 改完要运行 `rime/deploy.sh` 重新部署才生效。它会执行 `Squirrel --reload`，并等 `user.yaml` 里的 `var/last_build_time` 变化，以此确认部署完成。加 `--restart` 会先退出再启动 Squirrel 进程，然后部署。部署完成后再看 `~/Library/Rime/build/<name>.yaml`，确认改动编译进去了。
- 部署只会重建 Rime 的会话，已经处于英文（ascii）状态的输入框不一定会马上变回中文。验证按 App 设置的选项时，要先切到别的 App 再切回来。
- `patch` 写 `app_options/<bundle id>:` 时会替换这个 App 的整组选项，不会和原有选项合并。查 App 的 bundle id：`osascript -e 'id of app "iTerm"'`。
- 雾凇自带的 `squirrel.yaml` 把 `app_options` 全部注释掉了，所以它会盖掉 SharedSupport 里的默认值（默认值让 iTerm2、MacVim、Spotlight、Alfred 等打开时是英文）。如果删掉或替换了这份文件，那些默认值就会重新生效。iTerm2 已经在 `squirrel.custom.yaml` 里显式设了 `ascii_mode: false`。
- 本机找不到 Squirrel 的日志文件（`$TMPDIR` 和 `/tmp` 下都没有），所以判断部署是否成功只能看 `build/` 里的内容。
