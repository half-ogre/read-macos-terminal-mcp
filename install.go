package main

import (
	"fmt"
	"os"
	"os/exec"
	"strings"
)

const mcpServerName = "read-macos-terminal"

// getBinaryPath returns the absolute path to the current binary
var getBinaryPath = func() (string, error) {
	executable, err := os.Executable()
	if err != nil {
		return "", fmt.Errorf("failed to get executable path: %w", err)
	}
	return executable, nil
}

// runClaudeCmd executes a claude CLI command
var runClaudeCmd = func(args ...string) ([]byte, error) {
	cmd := exec.Command("claude", args...)
	return cmd.CombinedOutput()
}

func Install() error {
	binaryPath, err := getBinaryPath()
	if err != nil {
		return err
	}

	// Remove existing installation (ignore errors - may not exist)
	runClaudeCmd("mcp", "remove", mcpServerName, "--scope", "user")

	// Add the server
	output, err := runClaudeCmd("mcp", "add", mcpServerName, binaryPath, "--scope", "user")
	if err != nil {
		return fmt.Errorf("failed to add MCP server: %w\n%s", err, output)
	}

	fmt.Print(string(output))
	return nil
}

func Uninstall() error {
	output, err := runClaudeCmd("mcp", "remove", mcpServerName, "--scope", "user")
	outputStr := string(output)

	if err != nil {
		// "not found" is not an error
		if strings.Contains(outputStr, "not found") || strings.Contains(outputStr, "does not exist") {
			fmt.Printf("MCP server '%s' is not installed.\n", mcpServerName)
			return nil
		}
		return fmt.Errorf("failed to remove MCP server: %w\n%s", err, outputStr)
	}

	fmt.Print(outputStr)
	return nil
}
