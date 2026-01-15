# read-macos-terminal-mcp

An MCP server that provides read-only access to macOS Terminal.app windows and their contents.

## Requirements

- macOS
- Go 1.25+

## Installation

```bash
go install github.com/drew/read-macos-terminal-mcp@latest
```

### Claude Code

```bash
read-macos-terminal-mcp --install-claude
```

### Other MCP Clients

Add to your MCP client config:

```json
{
  "mcpServers": {
    "read-macos-terminal": {
      "command": "read-macos-terminal-mcp"
    }
  }
}
```

## Tools

### list_windows

Lists all Terminal.app windows with their tabs, TTYs, and running processes.

| Parameter | Type   | Description                                         |
|-----------|--------|-----------------------------------------------------|
| filter    | string | Filter by window name or process (case-insensitive) |

### get_tab_contents

Returns the text content of a terminal tab.

| Parameter | Type | Required | Description                                        |
|-----------|------|----------|----------------------------------------------------|
| window_id | int  | yes      | Window ID from list_windows                        |
| tab_index | int  | no       | Tab index, 1-based (default: 1)                    |
| limit     | int  | no       | Lines from end to return (default: 100, 0 for all) |

## Uninstall

### Claude Code

```bash
./read-macos-terminal-mcp --uninstall-claude
```

## License

This project is licensed under the terms found in the [LICENSE.md](LICENSE.md) file.

## Support

**No Support Guarantee:** This repository is provided as-is without any warranty or support guarantee, as outlined in the [LICENSE.md](LICENSE.md). While issues and pull requests are welcome, there are no guarantees of support or maintenance.
