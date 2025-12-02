<img width="1280" height="640" alt="agent-os-og" src="https://github.com/user-attachments/assets/f70671a2-66e8-4c80-8998-d4318af55d10" />

## Your system for spec-driven agentic development.

[Agent OS](https://buildermethods.com/agent-os) transforms AI coding agents from confused interns into productive developers. With structured workflows that capture your standards, your stack, and the unique details of your codebase, Agent OS gives your agents the specs they need to ship quality code on the first try—not the fifth.

Use it with:

✅ Claude Code, Cursor, or any other AI coding tool.

✅ New products or established codebases.

✅ Big features, small fixes, or anything in between.

✅ Any language or framework.

---

## Table of Contents

- [Documentation & Installation](#documentation--installation)
- [Technical Overview](#technical-overview)
  - [What is Agent OS?](#what-is-agent-os)
  - [Core Architecture](#core-architecture)
  - [How It Works](#how-it-works)
- [Project Structure](#project-structure)
- [Key Concepts](#key-concepts)
- [Installation & Usage](#installation--usage)
- [Follow Updates](#follow-updates--releases)
- [Creator](#created-by-brian-casel--builder-methods)

---

## Technical Overview

### What is Agent OS?

Agent OS is a **framework and toolchain for structured AI-assisted software development**. It provides:

1. **Structured Prompt Templates** - Agent definitions, commands, and workflows that guide AI assistants through complex development tasks
2. **Dynamic Compilation System** - A template processing engine that compiles prompts with project-specific context (standards, workflows, tech stack)
3. **Profile System** - Customizable configurations for different frameworks, languages, and development approaches
4. **Multi-Tool Integration** - Compatible with Claude Code, Cursor, Windsurf, and any AI coding tool

**The Problem It Solves:**
AI coding assistants often produce inconsistent code because they lack context about your:
- Coding standards and conventions
- Tech stack and architectural patterns
- Workflow preferences and quality requirements
- Project-specific constraints

**The Solution:**
Agent OS embeds this context directly into AI prompts through:
- **Standards Files**: Markdown documents defining your coding conventions
- **Agent Definitions**: Specialized prompts for different development roles (planner, implementer, verifier)
- **Workflows**: Step-by-step processes for common development tasks
- **Commands**: High-level instructions that orchestrate agents and inject standards

### Core Architecture

Agent OS uses a **two-tier installation model**:

```
┌─────────────────────────────────────────┐
│     Base Installation (~/agent-os)      │
│  ┌─────────────────────────────────┐   │
│  │ Scripts (installation/update)   │   │
│  ├─────────────────────────────────┤   │
│  │ Profiles (templates)            │   │
│  │  ├── default/                   │   │
│  │  │   ├── agents/               │   │
│  │  │   ├── commands/             │   │
│  │  │   ├── standards/            │   │
│  │  │   └── workflows/            │   │
│  │  └── [custom-profiles]/        │   │
│  ├─────────────────────────────────┤   │
│  │ config.yml (base settings)     │   │
│  └─────────────────────────────────┘   │
└─────────────────────────────────────────┘
                    │
                    │ compile & install
                    ↓
┌─────────────────────────────────────────┐
│     Project Installation                │
│  ┌─────────────────────────────────┐   │
│  │ agent-os/                       │   │
│  │  ├── config.yml (project)       │   │
│  │  ├── standards/                 │   │
│  │  └── commands/ (optional)       │   │
│  ├─────────────────────────────────┤   │
│  │ .claude/ (Claude Code)          │   │
│  │  ├── commands/agent-os/         │   │
│  │  ├── agents/agent-os/ (opt.)    │   │
│  │  └── skills/ (optional)         │   │
│  └─────────────────────────────────┘   │
└─────────────────────────────────────────┘
```

### How It Works

**1. Base Installation** (`base-install.sh`)
- Downloads Agent OS from GitHub to `~/agent-os`
- Contains master templates (profiles) and installation scripts
- One-time setup per machine

**2. Project Installation** (`project-install.sh`)
- Copies and compiles templates into your project
- Processes template tags:
  - `{{workflows/path}}` - Embeds workflow content
  - `{{standards/pattern}}` - Injects relevant standards
  - `{{IF condition}}` - Conditional compilation based on settings
  - `{{PHASE X: file}}` - Embeds multi-step command phases
- Generates output in format appropriate for your AI tool

**3. Template Compilation Process**

```
Source Template (~/agent-os/profiles/default/commands/write-spec.md)
  ↓
[ Parse Template Tags ]
  ├── Resolve {{workflows/specification/research-spec}}
  ├── Expand {{standards/global/*}}
  ├── Process {{IF use_claude_code_subagents}}
  └── Embed {{PHASE 1: @agent-os/commands/...}}
  ↓
[ Generate Output ]
  ├── Claude Code: .claude/commands/agent-os/write-spec.md
  ├── Agent OS: agent-os/commands/write-spec/write-spec.md
  └── Skills: .claude/skills/[standard-name]/SKILL.md
  ↓
[ Compiled Command Ready for AI ]
```

**4. Configuration-Driven Compilation**

Different settings produce different outputs:

| Setting | Effect |
|---------|--------|
| `claude_code_commands: true` | Installs commands in `.claude/commands/` |
| `use_claude_code_subagents: true` | Multi-agent architecture with delegation |
| `use_claude_code_subagents: false` | Single-agent with embedded phases |
| `standards_as_claude_code_skills: true` | Generates Skills for each standard |
| `agent_os_commands: true` | Installs commands in `agent-os/commands/` |

---

## Project Structure

```
agent-os/
├── scripts/                    # Installation and management scripts
│   ├── base-install.sh        # Install Agent OS base to ~/agent-os
│   ├── project-install.sh     # Install Agent OS into a project
│   ├── project-update.sh      # Update existing project installation
│   ├── create-profile.sh      # Create custom profiles
│   └── common-functions.sh    # Shared utilities (YAML parsing, compilation, etc.)
│
├── profiles/                   # Profile templates
│   └── default/               # Default profile (starting point)
│       ├── agents/            # Agent definitions (specialized roles)
│       │   ├── implementer.md
│       │   ├── spec-writer.md
│       │   ├── product-planner.md
│       │   └── ...
│       ├── commands/          # High-level command templates
│       │   ├── plan-product/
│       │   ├── write-spec/
│       │   ├── create-tasks/
│       │   ├── implement-tasks/
│       │   └── ...
│       ├── standards/         # Coding standards and conventions
│       │   ├── global/        # Language-agnostic standards
│       │   ├── frontend/      # Frontend-specific standards
│       │   ├── backend/       # Backend-specific standards
│       │   └── testing/       # Testing standards
│       ├── workflows/         # Reusable workflow snippets
│       │   ├── planning/
│       │   ├── specification/
│       │   └── implementation/
│       └── claude-code-skill-template.md  # Template for Skills generation
│
├── config.yml                 # Base installation configuration
├── README.md                  # This file
├── CHANGELOG.md              # Version history
└── LICENSE                   # MIT License

```

## Key Concepts

### 1. Profiles

**Profiles** are template collections that define how Agent OS behaves. They contain:
- Agent definitions (specialized AI roles)
- Command templates (high-level workflows)
- Standards (coding conventions)
- Workflows (reusable process snippets)

**Profile Inheritance:**
Profiles can inherit from other profiles, allowing you to:
```
default → rails → rails-api
```
- `rails-api` inherits from `rails`
- `rails` inherits from `default`
- Each can override specific files or exclude inherited ones

**Creating Custom Profiles:**
```bash
~/agent-os/scripts/create-profile.sh --name my-profile --inherit-from default
```

### 2. Template Compilation

Agent OS uses a **template tag system** to inject dynamic content:

| Tag | Purpose | Example |
|-----|---------|---------|
| `{{workflows/path}}` | Embed workflow content | `{{workflows/specification/research-spec}}` |
| `{{standards/pattern}}` | Inject standards files | `{{standards/global/*}}` |
| `{{IF flag}}` | Conditional compilation | `{{IF use_claude_code_subagents}}` |
| `{{UNLESS flag}}` | Inverse conditional | `{{UNLESS use_claude_code_subagents}}` |
| `{{PHASE X: file}}` | Embed command phase | `{{PHASE 1: @agent-os/commands/...}}` |

**Example Template:**
```markdown
# Write Specification

You are a technical specification writer.

## Process

{{workflows/specification/research-spec}}

## Standards

Follow these coding standards:
{{standards/global/*}}

{{IF use_claude_code_subagents}}
Delegate implementation to the implementer agent.
{{ENDIF use_claude_code_subagents}}
```

**Compiled Output:**
- Workflows are expanded inline
- Standards are listed as file references or Skills
- Conditionals are resolved based on config

### 3. Multi-Agent vs Single-Agent

**Multi-Agent Mode** (`use_claude_code_subagents: true`):
- Commands delegate to specialized agents using Claude Code's Task tool
- Agent definitions installed in `.claude/agents/agent-os/`
- Commands act as orchestrators
- Better for complex workflows with clear role separation

**Single-Agent Mode** (`use_claude_code_subagents: false`):
- Commands contain all instructions inline (phases embedded)
- No separate agent files needed
- Simpler for straightforward tasks
- Compatible with more AI tools

### 4. Standards as Skills vs File References

**Skills Mode** (`standards_as_claude_code_skills: true`):
- Each standard becomes a Claude Code Skill
- Skills are proactively loaded when relevant
- Better discoverability and context management
- Requires Claude Code

**File Reference Mode** (`standards_as_claude_code_skills: false`):
- Standards injected as `@agent-os/standards/...` references
- Works with any AI tool
- Requires manual invocation
- More explicit control

---

## Installation & Usage

### Quick Start

**1. Install Base Agent OS (one-time setup)**
```bash
curl -sSL https://raw.githubusercontent.com/buildermethods/agent-os/main/scripts/base-install.sh | bash
```

**2. Navigate to your project**
```bash
cd /path/to/your/project
```

**3. Install Agent OS in your project**
```bash
~/agent-os/scripts/project-install.sh
```

**4. Start using commands**

With Claude Code:
```bash
# In Claude Code CLI
/plan-product
/write-spec
/implement-tasks
```

**5. Update your installation**
```bash
# Get latest base templates
curl -sSL https://raw.githubusercontent.com/buildermethods/agent-os/main/scripts/base-install.sh | bash

# Update project installation
~/agent-os/scripts/project-update.sh
```

### Advanced Configuration

**Customize installation settings:**
```bash
# Use different profile
~/agent-os/scripts/project-install.sh --profile rails

# Disable subagents (single-agent mode)
~/agent-os/scripts/project-install.sh --use-claude-code-subagents false

# Enable Skills for standards
~/agent-os/scripts/project-install.sh --standards-as-claude-code-skills true

# Install for non-Claude Code tools
~/agent-os/scripts/project-install.sh --agent-os-commands true

# Preview changes without applying
~/agent-os/scripts/project-install.sh --dry-run
```

**Create custom profile:**
```bash
~/agent-os/scripts/create-profile.sh --name my-stack --inherit-from default
```

**Update with configuration changes:**
```bash
~/agent-os/scripts/project-update.sh --use-claude-code-subagents false --overwrite-all
```

---

### Documentation & Installation

Full docs, installation guides, & best practices 👉 [buildermethods.com/agent-os](https://buildermethods.com/agent-os)

---

### Follow updates & releases

Read the [changelog](CHANGELOG.md)

[Subscribe to be notified of major new releases of Agent OS](https://buildermethods.com/agent-os)

---

### Created by Brian Casel @ Builder Methods

Created by Brian Casel, the creator of [Builder Methods](https://buildermethods.com), where Brian helps professional software developers and teams build with AI.

Get Brian's free resources on building with AI:
- [Builder Briefing newsletter](https://buildermethods.com)
- [YouTube](https://youtube.com/@briancasel)

Join [Builder Methods Pro](https://buildermethods.com/pro) for official support and connect with our community of AI-first builders:
