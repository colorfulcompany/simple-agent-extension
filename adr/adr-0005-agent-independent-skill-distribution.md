---
title: "ADR-0005: Agent 非依存 skill の skills.sh 向け配布"
status: "Accepted"
date: "2026-12-05"
authors: "T.Watanabe (maintainer)"
tags: ["architecture", "decision", "distribution", "skill"]
supersedes: ""
superseded_by: ""
---

# ADR-0005: Agent 非依存 skill の skills.sh 向け配布

## Status

Proposed | **Accepted** | Rejected | Superseded | Deprecated

## Context

- source package で管理している skill を、このツールを持たない人にも配りたい。
- Agent Skills 仕様（`SKILL.md` と同梱ファイル）は複数の Agent が共通に読む形式である。`npx skills add owner/repo` は Git リポジトリからこの形式の skill を探してインストールし、skills.sh はそのインストール数をもとに skill を一覧にする。gem のインストールも npm での公開も要らない。
- source package はそのままでは仕様に合わない。`name` や `description` が `metadata.yaml` にある場合があり、`metadata.yaml` は `skills` CLI が読まない。Agent 固有の定義（`deploy_to`、`adaptive`、`static.agents`）も表現できない。
- ADR-0003 の shared artifact は Agent の共有配置先に基づく判定であり、Agent 非依存の形式に変換できるかどうかの判定ではない。

## Decision

### `dist` subcommand は Agent 定義を介さずに skill だけを書き出す

- source root の skill を、dist root（既定 `./dist`）に `<name>/SKILL.md` と同梱ファイルとして書き出す。本文と同梱ファイルはそのまま保ち、`metadata.yaml` は含めない。
- Agent 固有の定義（`deploy_to`、`adaptive`、`static.agents`）を持つ skill は skip する。

### 仕様への適合は検査せず、エコシステムのツールに任せる

- 仕様と `skills` CLI の機能を本ツールで再現しない。
- 名前の形式、`description` の有無や長さ、名前の重複などは `dist` で検査しない。これらの確認は package を用意する作者の責任とし、`npx skills add . --list` や `skills-ref validate` で確認するよう文書で案内する。

### dist root を `skills.sh.json` に登録する

- 作業ディレクトリ（リポジトリのルート）の `skills.sh.json` の `paths` に dist root を加える。これで `skills` CLI は、リポジトリ内の他のファイルと区別して dist root から skill を探す（2026-12 時点の `npx skills` で確認）。

## Consequences

### Positive

- **POS-001**: 利用者は `npx skills add` だけで skill を導入でき、このツールも Ruby も要らない。
- **POS-002**: Agent 依存の skill が誤って配布されず、飛ばした理由が作者に見える。
- **POS-003**: 外部仕様の変化に追随する検査を持たないので、実装が小さく保守しやすい。

### Negative

- **NEG-001**: skill 本文が特定の Agent や別の skill に依存していても検出できない。

## Alternatives Considered

### `skills.sh.json` で `packages/` を直接探索させる

- **ALT-001**: **Description**: `"paths": ["./packages"]` を指定して、source tree をそのまま `skills` CLI に探索させる。
- **ALT-002**: **Rejection Reason**: `metadata.yaml` の合成と除外、解決済みの名前での配置、Agent 依存 skill の除外が行われない。`SKILL.md` だけで仕様を満たす package に限られる。

### `dist` で仕様への適合を検査する

- **ALT-003**: **Description**: 名前の形式、`description` の長さ、名前の重複などを検査し、違反する skill を飛ばす。
- **ALT-004**: **Rejection Reason**: 外部の仕様と CLI の変化に追随し続ける必要がある。専用の検査ツールがすでにある。

### 一時ディレクトリで組み立ててから置き換える

- **ALT-005**: **Description**: dist の安全性を考慮し、一時ディレクトリに書き出してから dist root と置き換え、失敗時は元の内容を残す。
- **ALT-006**: **Rejection Reason**: 手元で実行する CLI としては過剰で、既存コマンドの設計とも合わない。失敗しても再実行すればよい。

## References

- **REF-001**: ADR-0002（`deploy_to`、`adaptive`、`static`）、ADR-0003（shared artifact）
- **REF-002**: `README.md`「Distributing skills through skills.sh」
- **REF-003**: [Agent Skills 仕様](https://agentskills.io/specification)
- **REF-004**: [`skills` CLI: skill の作成と探索規則](https://github.com/vercel-labs/skills/blob/7a5e920bead4b1039a6d6df5d7e1163b7b09423a/docs/creating-skills.md)
- **REF-005**: [`skills` CLI: コマンド](https://github.com/vercel-labs/skills/blob/7a5e920bead4b1039a6d6df5d7e1163b7b09423a/docs/commands.md)
- **REF-006**: [`skills` CLI: `skills.sh.json` の探索パス実装](https://github.com/vercel-labs/skills/blob/7a5e920bead4b1039a6d6df5d7e1163b7b09423a/src/skills-sh-config.ts)
- **REF-007**: [skills-ref](https://github.com/agentskills/agentskills/tree/83021e2be457a9b6679148719c1f6074f0ad975e/skills-ref)
- **REF-008**: [skills.sh FAQ](https://skills.sh/docs/faq)
