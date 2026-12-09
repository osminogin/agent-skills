# Volodya's agent skills

My personal collection of skills for AI coding agents.

## Structure

```text
skills/
  <skill-name>/
    SKILL.md
```

## Skills

...

## Installation

Clone the repository and run [`install.sh`](install.sh) to symlink skills from `skills/` into your agent directories:

```bash
git clone https://github.com/osminogin/agent-skills.git
cd agent-skills
./install.sh
```

### Targets

By default, skills are linked to all supported targets:

| Target | Directory |
| --- | --- |
| `shared` | `~/.agents/skills` |
| `claude` | `~/.claude/skills` |
| `antigravity` | `~/.gemini/config/skills` |

### Usage

```text
./install.sh [-t shared,claude,antigravity] [-d] [skill ...]
```

Examples:

```bash
# Install all skills to all targets
./install.sh

# Install to specific target(s)
./install.sh -t shared,claude

# Install specific skill(s)
./install.sh <skill-name>

# Remove installed symlinks (all targets or selected targets/skills)
./install.sh -d
./install.sh -d -t claude <skill-name>
```

## License

This repository is licensed under the [MIT License](LICENSE).
