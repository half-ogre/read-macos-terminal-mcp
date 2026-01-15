package main

import (
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestInstall(t *testing.T) {
	t.Run("calls_claude_mcp_add_with_correct_arguments", func(t *testing.T) {
		var capturedArgs []string
		originalRunClaudeCmd := runClaudeCmd
		runClaudeCmd = func(args ...string) ([]byte, error) {
			capturedArgs = args
			return []byte("Added stdio MCP server read-macos-terminal\n"), nil
		}
		t.Cleanup(func() { runClaudeCmd = originalRunClaudeCmd })

		originalGetBinaryPath := getBinaryPath
		getBinaryPath = func() (string, error) { return "/the/binary/path", nil }
		t.Cleanup(func() { getBinaryPath = originalGetBinaryPath })

		err := Install()

		assert.NoError(t, err)
		assert.Equal(t, []string{"mcp", "add", "read-macos-terminal", "/the/binary/path", "--scope", "user"}, capturedArgs)
	})
}

func TestUninstall(t *testing.T) {
	t.Run("calls_claude_mcp_remove_with_correct_arguments", func(t *testing.T) {
		var capturedArgs []string
		originalRunClaudeCmd := runClaudeCmd
		runClaudeCmd = func(args ...string) ([]byte, error) {
			capturedArgs = args
			return []byte("Removed MCP server read-macos-terminal\n"), nil
		}
		t.Cleanup(func() { runClaudeCmd = originalRunClaudeCmd })

		err := Uninstall()

		assert.NoError(t, err)
		assert.Equal(t, []string{"mcp", "remove", "read-macos-terminal", "--scope", "user"}, capturedArgs)
	})
}
