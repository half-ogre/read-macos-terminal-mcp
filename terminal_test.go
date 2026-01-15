package main

import (
	"context"
	"os/exec"
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestListWindows(t *testing.T) {
	t.Run("returns_parsed_windows_when_osascript_succeeds", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", `[{"id":123,"name":"the window","tabs":[{"index":1,"tty":"/dev/ttys000","busy":false,"processes":["login","-zsh"]}]}]`)
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := ListWindows(context.Background(), "")

		assert.NoError(t, err)
		assert.NotNil(t, result)
		assert.Len(t, result.Windows, 1)
		assert.Equal(t, 123, result.Windows[0].ID)
		assert.Equal(t, "the window", result.Windows[0].Name)
		assert.Len(t, result.Windows[0].Tabs, 1)
		assert.Equal(t, 1, result.Windows[0].Tabs[0].Index)
		assert.Equal(t, "/dev/ttys000", result.Windows[0].Tabs[0].TTY)
		assert.False(t, result.Windows[0].Tabs[0].Busy)
		assert.Equal(t, []string{"login", "-zsh"}, result.Windows[0].Tabs[0].Processes)
	})

	t.Run("filters_windows_by_name", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", `[{"id":1,"name":"project-foo","tabs":[]},{"id":2,"name":"project-bar","tabs":[]}]`)
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := ListWindows(context.Background(), "foo")

		assert.NoError(t, err)
		assert.Len(t, result.Windows, 1)
		assert.Equal(t, "project-foo", result.Windows[0].Name)
	})

	t.Run("filters_windows_by_process", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", `[{"id":1,"name":"window1","tabs":[{"index":1,"tty":"","busy":false,"processes":["node"]}]},{"id":2,"name":"window2","tabs":[{"index":1,"tty":"","busy":false,"processes":["python"]}]}]`)
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := ListWindows(context.Background(), "node")

		assert.NoError(t, err)
		assert.Len(t, result.Windows, 1)
		assert.Equal(t, "window1", result.Windows[0].Name)
	})

	t.Run("returns_an_error_when_osascript_returns_invalid_json", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", `not valid json`)
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := ListWindows(context.Background(), "")

		assert.Nil(t, result)
		assert.Error(t, err)
		assert.Contains(t, err.Error(), "failed to parse window list")
	})

	t.Run("returns_an_error_when_osascript_fails", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("false")
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := ListWindows(context.Background(), "")

		assert.Nil(t, result)
		assert.Error(t, err)
	})

	t.Run("returns_empty_list_when_no_windows", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", `[]`)
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := ListWindows(context.Background(), "")

		assert.NoError(t, err)
		assert.NotNil(t, result)
		assert.Len(t, result.Windows, 0)
	})
}

func TestGetTabContents(t *testing.T) {
	t.Run("returns_tab_contents_when_osascript_succeeds", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", "line1\nline2\nline3")
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := GetTabContents(context.Background(), 123, 1, 0)

		assert.NoError(t, err)
		assert.Equal(t, "line1\nline2\nline3", result)
	})

	t.Run("returns_last_n_lines_when_limit_specified", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", "line1\nline2\nline3\nline4\nline5")
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := GetTabContents(context.Background(), 123, 1, 2)

		assert.NoError(t, err)
		assert.Equal(t, "line4\nline5", result)
	})

	t.Run("returns_all_lines_when_limit_exceeds_content", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("echo", "line1\nline2")
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := GetTabContents(context.Background(), 123, 1, 100)

		assert.NoError(t, err)
		assert.Equal(t, "line1\nline2", result)
	})

	t.Run("returns_an_error_when_osascript_fails", func(t *testing.T) {
		originalExecCommand := execCommand
		execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
			return exec.Command("false")
		}
		t.Cleanup(func() { execCommand = originalExecCommand })

		result, err := GetTabContents(context.Background(), 0, 0, 0)

		assert.Empty(t, result)
		assert.Error(t, err)
	})
}

func TestParseWindowID(t *testing.T) {
	t.Run("parses_float64_value", func(t *testing.T) {
		args := map[string]any{"window_id": float64(123)}

		result, err := parseWindowID(args)

		assert.NoError(t, err)
		assert.Equal(t, 123, result)
	})

	t.Run("parses_int_value", func(t *testing.T) {
		args := map[string]any{"window_id": 456}

		result, err := parseWindowID(args)

		assert.NoError(t, err)
		assert.Equal(t, 456, result)
	})

	t.Run("parses_string_value", func(t *testing.T) {
		args := map[string]any{"window_id": "789"}

		result, err := parseWindowID(args)

		assert.NoError(t, err)
		assert.Equal(t, 789, result)
	})

	t.Run("returns_an_error_when_window_id_missing", func(t *testing.T) {
		args := map[string]any{}

		result, err := parseWindowID(args)

		assert.Equal(t, 0, result)
		assert.EqualError(t, err, "window_id is required")
	})

	t.Run("returns_an_error_for_invalid_type", func(t *testing.T) {
		args := map[string]any{"window_id": []int{1, 2, 3}}

		result, err := parseWindowID(args)

		assert.Equal(t, 0, result)
		assert.EqualError(t, err, "window_id must be a number")
	})
}

func TestParseTabIndex(t *testing.T) {
	t.Run("returns_default_when_missing", func(t *testing.T) {
		args := map[string]any{}

		result := parseTabIndex(args)

		assert.Equal(t, 1, result)
	})

	t.Run("parses_float64_value", func(t *testing.T) {
		args := map[string]any{"tab_index": float64(3)}

		result := parseTabIndex(args)

		assert.Equal(t, 3, result)
	})

	t.Run("parses_int_value", func(t *testing.T) {
		args := map[string]any{"tab_index": 5}

		result := parseTabIndex(args)

		assert.Equal(t, 5, result)
	})
}

func TestParseLimit(t *testing.T) {
	t.Run("returns_default_100_when_missing", func(t *testing.T) {
		args := map[string]any{}

		result := parseLimit(args)

		assert.Equal(t, 100, result)
	})

	t.Run("parses_float64_value", func(t *testing.T) {
		args := map[string]any{"limit": float64(50)}

		result := parseLimit(args)

		assert.Equal(t, 50, result)
	})

	t.Run("parses_int_value", func(t *testing.T) {
		args := map[string]any{"limit": 25}

		result := parseLimit(args)

		assert.Equal(t, 25, result)
	})
}

func TestParseFilter(t *testing.T) {
	t.Run("returns_empty_when_missing", func(t *testing.T) {
		args := map[string]any{}

		result := parseFilter(args)

		assert.Equal(t, "", result)
	})

	t.Run("parses_string_value", func(t *testing.T) {
		args := map[string]any{"filter": "the-filter"}

		result := parseFilter(args)

		assert.Equal(t, "the-filter", result)
	})
}
