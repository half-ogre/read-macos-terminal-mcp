package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"os"

	"github.com/modelcontextprotocol/go-sdk/mcp"
)

func main() {
	installFlag := flag.Bool("install-claude", false, "Install MCP server in Claude Code settings")
	uninstallFlag := flag.Bool("uninstall-claude", false, "Uninstall MCP server from Claude Code settings")
	flag.Parse()

	if *installFlag {
		if err := Install(); err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		return
	}

	if *uninstallFlag {
		if err := Uninstall(); err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		return
	}

	// Run as MCP server
	if err := runServer(); err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		os.Exit(1)
	}
}

func runServer() error {
	server := mcp.NewServer(&mcp.Implementation{
		Name:    "read-macos-terminal",
		Version: "1.0.0",
	}, nil)

	// Register list_windows tool
	server.AddTool(&mcp.Tool{
		Name:        "list_windows",
		Description: "List all Terminal.app windows with their tabs and metadata. Use filter to search by window name or process.",
		InputSchema: json.RawMessage(`{
			"type": "object",
			"properties": {
				"filter": {
					"type": "string",
					"description": "Filter windows by name or process (case-insensitive substring match)"
				}
			}
		}`),
	}, handleListWindowsRaw)

	// Register get_tab_contents tool
	server.AddTool(&mcp.Tool{
		Name:        "get_tab_contents",
		Description: "Get the text content of a specific terminal tab. Returns plain text, last N lines.",
		InputSchema: json.RawMessage(`{
			"type": "object",
			"properties": {
				"window_id": {
					"type": "integer",
					"description": "The window ID from list_windows"
				},
				"tab_index": {
					"type": "integer",
					"description": "The tab index within the window (1-based, defaults to 1)"
				},
				"limit": {
					"type": "integer",
					"description": "Number of lines to return from the end (defaults to 100, use 0 for all)"
				}
			},
			"required": ["window_id"]
		}`),
	}, handleGetTabContentsRaw)

	return server.Run(context.Background(), &mcp.StdioTransport{})
}

func handleListWindowsRaw(ctx context.Context, req *mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	var args map[string]any
	if req.Params.Arguments != nil {
		if err := json.Unmarshal(req.Params.Arguments, &args); err != nil {
			return &mcp.CallToolResult{
				IsError: true,
				Content: []mcp.Content{
					&mcp.TextContent{Text: fmt.Sprintf("Error parsing arguments: %v", err)},
				},
			}, nil
		}
	}

	filter := parseFilter(args)

	result, err := ListWindows(ctx, filter)
	if err != nil {
		return &mcp.CallToolResult{
			IsError: true,
			Content: []mcp.Content{
				&mcp.TextContent{Text: fmt.Sprintf("Error: %v", err)},
			},
		}, nil
	}

	output, err := json.MarshalIndent(result, "", "  ")
	if err != nil {
		return &mcp.CallToolResult{
			IsError: true,
			Content: []mcp.Content{
				&mcp.TextContent{Text: fmt.Sprintf("Error marshaling result: %v", err)},
			},
		}, nil
	}

	return &mcp.CallToolResult{
		Content: []mcp.Content{
			&mcp.TextContent{Text: string(output)},
		},
	}, nil
}

func handleGetTabContentsRaw(ctx context.Context, req *mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	var args map[string]any
	if err := json.Unmarshal(req.Params.Arguments, &args); err != nil {
		return &mcp.CallToolResult{
			IsError: true,
			Content: []mcp.Content{
				&mcp.TextContent{Text: fmt.Sprintf("Error parsing arguments: %v", err)},
			},
		}, nil
	}

	windowID, err := parseWindowID(args)
	if err != nil {
		return &mcp.CallToolResult{
			IsError: true,
			Content: []mcp.Content{
				&mcp.TextContent{Text: fmt.Sprintf("Error: %v", err)},
			},
		}, nil
	}

	tabIndex := parseTabIndex(args)
	limit := parseLimit(args)

	contents, err := GetTabContents(ctx, windowID, tabIndex, limit)
	if err != nil {
		return &mcp.CallToolResult{
			IsError: true,
			Content: []mcp.Content{
				&mcp.TextContent{Text: fmt.Sprintf("Error: %v", err)},
			},
		}, nil
	}

	return &mcp.CallToolResult{
		Content: []mcp.Content{
			&mcp.TextContent{Text: contents},
		},
	}, nil
}
