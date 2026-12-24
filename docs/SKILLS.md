# Skill catalog

This catalog covers third-party skills, plugins and MCP servers that work alongside agent-kit. When recommended skills are enabled, `install.ps1` installs the default tier. Read each repository's SKILL.md and scripts before installing.

Install commands below come from each project's README or listing (checked 2026-12-15). Re-check the repo before running one.

## Which skills each project type needs

Data: the `projects` field in `config/skills.json`. Agents check it at project start with `tools/install-skills.ps1 -List -For <type>` and use what is installed. They name what is missing, say what each adds to the project, and ask "shall I install?". Nothing is bundled and nothing is installed without a yes. "Must have" means strongly recommended: a project can start without it.

| Project type | Must have | Useful |
|---|---|---|
| Every type | grill-me (always first), superpowers | llm-council, skillspector |
| `web` | impeccable | claude-seo, graphify, archify |
| `mobile` | material-3 | graphify, archify |
| `desktop` | | impeccable (HTML and CSS interfaces), graphify, archify |
| `backend` | | graphify, archify |
| `video` | | viral-content |
| `writing` | humanizer | claude-blog, last30days |
| `launch` | claude-seo | humanizer, claude-blog, hormozi-skills, last30days |

## Where each skill goes

Install with `tools/install-skills.ps1` (`-List` shows the catalog in `config/skills.json`). Reviewed clones live in `KIT/vendor/` and are pinned in `vendor.lock.json`.

| Placement | Skills | How |
|---|---|---|
| Every app, every project (agent-kit default tier, offered by `install.ps1`) | caveman, superpowers, humanizer | Claude plugins, plus skill junctions for Codex and pointer stubs for agy. Every app's global rules tell it to check `tools/install-skills.ps1 -List` (one-line summaries) and install only the missing skill it needs with `-Ids <id>` |
| Every app, on demand (research and decisions) | last30days, llm-council, grill-me | Skill junctions for Claude and Codex, stubs for agy. last30days is installed as a skill, not a plugin, to skip its per-turn Stop hook |
| Design | impeccable, material-3 | Claude plugins installed **disabled**, because impeccable runs hooks in every session. Project start offers `claude plugin enable <pluginId> --scope project` in projects that need them. Skill junctions for Codex and pointer stubs for agy |
| Project tools, offered at project start | skillspector, graphify, archify | skillspector and graphify are command line tools: `-Ids` prints their install commands. archify links into every app from a 165 MB checkout. A copy installed another way counts as installed |
| Product launch and websites | claude-seo, claude-blog, hormozi-skills | Claude plugins installed **disabled**. Turn on inside a project with `claude plugin enable <pluginId> --scope project`. claude-seo runs a hook on every Read/Edit/Grep while enabled |
| Video projects | HyperFrames, Remotion, viral-content (opt-in) | viral-content is project scope: `install-skills.ps1 -Ids viral-content -Project <dir>`. Skip it where a project already has hook and caption skills |
| Content publishing | Postiz (self-hosted), n8n | Server installs, not skills. Postiz pairs with a publishing app; n8n is parked |
| Parked | Agent Reach, Firecrawl, Exa, DataForSEO, Open SEO, Activepieces, Playwright MCP, Browser Use, Composio, The Agency, VoltAgent subagents | Install when a task needs one. Agent Reach's installer runs remote install scripts: read it first |

## Tier 1: defaults for every project

Install caveman first; add the others only when a task needs them.

| Skill | Repo | Does | Install (Claude Code) |
|---|---|---|---|
| caveman | `juliusBrussee/caveman` | Terse output, fewer tokens | `/plugin marketplace add juliusBrussee/caveman` then `/plugin install caveman@caveman` |
| superpowers | `obra/superpowers` (in `claude-plugins-official`) | Process skills: brainstorm, plan, TDD, debug, verify | `/plugin install superpowers@claude-plugins-official` |
| humanizer | `blader/humanizer` (MIT) | Removes AI-writing patterns from prose | `/plugin marketplace add blader/humanizer` then `/plugin install humanizer@humanizer` |

## Tools: offered for code projects

Checked 2026-12-21.

| Tool | Repo | Does | Install |
|---|---|---|---|
| SkillSpector | `NVIDIA/SkillSpector` (Apache 2.0) | Scans a skill for malicious code, prompt injection and data theft before you install it | `uv tool install --python 3.13 skillspector`, then `skillspector scan <repo URL> --no-llm`. It sends dependency names to OSV.dev |
| Graphify | `Graphify-Labs/graphify` (Apache 2.0) | Turns a codebase into a graph agents can query | `uv tool install graphifyy`, then `graphify install` per app |
| Archify | `tt-a1i/archify` (Apache 2.0) | Interactive architecture and workflow diagrams, PR walkthroughs | `tools/install-skills.ps1 -Ids archify` |

## Tier 2: research and web access

| Skill | Repo | Does | Notes |
|---|---|---|---|
| Agent Reach | `Panniantong/Agent-Reach` (MIT, beta) | CLI layer routing agents to web, YouTube, GitHub, RSS, Reddit, X | `agent-reach install --env=auto`; `agent-reach doctor` |
| last30days | `mvanhorn/last30days-skill` | Topic research over the last 30 days (Reddit, X, HN, GitHub, Polymarket) | `npx skills add https://github.com/mvanhorn/last30days-skill --skill last30days`; some sources need API keys |
| Firecrawl | Firecrawl MCP | Scrape and crawl pages to markdown | API key; paid tiers |
| Exa | Exa MCP | Semantic web search | API key; paid tiers |

## Tier 3: product launch and SEO

| Skill | Repo | Does | Needs |
|---|---|---|---|
| claude-seo | `AgriciDaniel/claude-seo` (MIT) | Site audits: technical, content, AI search (GEO) | `/plugin marketplace add AgriciDaniel/claude-seo` |
| claude-blog | `AgriciDaniel/claude-blog` (MIT) | Blog strategy, writing, audit, GEO, calendar | `/plugin marketplace add AgriciDaniel/claude-blog` |
| Search Console MCP | community only, e.g. `surendranb/google-search-console-mcp` | GSC performance, indexing, sitemaps | Google OAuth; no official Google server |
| DataForSEO MCP | `dataforseo/mcp-server-typescript` (official) | Keyword volume, SERP, backlinks data | DataForSEO account, pay per call |
| Open SEO | `every-app/open-seo` (MIT) | Self-hosted Semrush/Ahrefs alternative, ships skills and MCP | DataForSEO key |
| GEO-SEO | not verified | AI-citation audits | Find the repo before use |

Use for content work: DataForSEO or Open SEO for title, description and tag keywords; claude-blog to turn a video into a blog post; humanizer as the last pass on any description. claude-seo, GEO-SEO and Search Console MCP audit websites, so keep them in the launch flow only.

## Tier 4: video and social

| Skill | Repo | Does |
|---|---|---|
| HyperFrames | `heygen-com/hyperframes` (Apache 2.0) | HTML compositions rendered to video |
| Remotion | `remotion` plugin | React-based video |
| Postiz | `gitroomhq/postiz-app` (compose: `gitroomhq/postiz-docker-compose`); MCP at Settings > Developers > Public API | Self-hostable social scheduler; public API rate-limited (30 req/hour default per one listing) |
| Viral content | no canonical repo; e.g. `vyralcontent/content-skills` (`viral-short-form`) | Hook and format frameworks |

## Tier 5: automation (parked, not needed yet)

| Tool | Repo | Notes |
|---|---|---|
| n8n MCP | `czlonkowski/n8n-mcp` | Lets agents read node docs and build n8n workflows |
| n8n skills | `czlonkowski/n8n-skills` (MIT); official `n8n-io/skills` (Apache 2.0) | Workflow-building skills; need n8n-mcp in `.mcp.json` |
| Activepieces | `activepieces/activepieces` | n8n alternative with MCP pieces |
| Playwright MCP | `microsoft/playwright-mcp` | Browser automation for agents |
| Browser Use | `browser-use/browser-use` | LLM browser agent |
| Composio | `ComposioHQ/composio` | Hosted tool and OAuth layer for many apps |

## Tier 6: business and multi-agent

| Skill | Repo | Notes |
|---|---|---|
| LLM Council | `tenfoldmarc/llm-council-skill` or `amgadelgamal/claude-council` | Several advisors plus peer review via subagents. Avoid `aiwithremy/claude-skills-llm-council`: it fetches its SKILL.md remotely at runtime (flagged in a Snyk/Tessl audit). |
| Grill Me | `mattpocock/skills` (MIT) | Interviews you in rounds about a plan or idea until every decision is settled. Run `/grill-me`, or say "grill me". Installs only `grill-me` and the `grilling` skill it calls; the rest of the repo overlaps superpowers. |
| Hormozi skills | `alexsmedile/hormozi-skills` | Offers, pricing, hooks, landing copy |
| The Agency | `msitarzewski/agency-agents` | Large set of persona agents copied to `~/.claude/agents/` |
| 100+ subagents | `VoltAgent/awesome-claude-code-subagents` | Dev-focused subagent configs |
| Shopify | Shopify connector (claude.ai) | Store setup and admin |

Large agent packs (The Agency, VoltAgent) add many agent descriptions to every session's context. Install only the few agents a project uses.
