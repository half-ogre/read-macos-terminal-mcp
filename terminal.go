package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os/exec"
	"strconv"
	"strings"
)

type Tab struct {
	Index     int      `json:"index"`
	TTY       string   `json:"tty"`
	Busy      bool     `json:"busy"`
	Processes []string `json:"processes"`
}

type Window struct {
	ID   int    `json:"id"`
	Name string `json:"name"`
	Tabs []Tab  `json:"tabs"`
}

type ListWindowsResult struct {
	Windows []Window `json:"windows"`
}

// execCommand is a variable to allow faking in tests
var execCommand = func(ctx context.Context, name string, args ...string) *exec.Cmd {
	return exec.CommandContext(ctx, name, args...)
}

const listWindowsScript = `
tell application "Terminal"
	set output to "["
	set first_window to true
	set tab_idx to 1
	repeat with w in windows
		if not first_window then set output to output & ","
		set first_window to false
		set escaped_name to my escapeJSON(name of w)
		set output to output & "{\"id\":" & (id of w) & ",\"name\":\"" & escaped_name & "\",\"tabs\":["
		set first_tab to true
		set tab_idx to 1
		repeat with t in tabs of w
			if not first_tab then set output to output & ","
			set first_tab to false
			set escaped_tty to my escapeJSON(tty of t)
			set output to output & "{\"index\":" & tab_idx & ",\"tty\":\"" & escaped_tty & "\",\"busy\":" & (busy of t) & ",\"processes\":["
			set proc_list to processes of t
			set first_proc to true
			repeat with p in proc_list
				if not first_proc then set output to output & ","
				set first_proc to false
				set escaped_proc to my escapeJSON(p)
				set output to output & "\"" & escaped_proc & "\""
			end repeat
			set output to output & "]}"
			set tab_idx to tab_idx + 1
		end repeat
		set output to output & "]}"
	end repeat
	set output to output & "]"
	return output
end tell

on escapeJSON(str)
	set escaped to ""
	repeat with c in characters of (str as text)
		if c is "\"" then
			set escaped to escaped & "\\\""
		else if c is "\\" then
			set escaped to escaped & "\\\\"
		else
			set escaped to escaped & c
		end if
	end repeat
	return escaped
end escapeJSON
`

func ListWindows(ctx context.Context, filter string) (*ListWindowsResult, error) {
	cmd := execCommand(ctx, "osascript", "-e", listWindowsScript)
	output, err := cmd.Output()
	if err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok {
			return nil, fmt.Errorf("osascript failed: %s", string(exitErr.Stderr))
		}
		return nil, fmt.Errorf("failed to execute osascript: %w", err)
	}

	var windows []Window
	if err := json.Unmarshal(output, &windows); err != nil {
		return nil, fmt.Errorf("failed to parse window list: %w", err)
	}

	// Filter windows if filter is provided
	if filter != "" {
		filter = strings.ToLower(filter)
		var filtered []Window
		for _, w := range windows {
			// Match against window name
			if strings.Contains(strings.ToLower(w.Name), filter) {
				filtered = append(filtered, w)
				continue
			}
			// Match against processes in any tab
			for _, tab := range w.Tabs {
				for _, proc := range tab.Processes {
					if strings.Contains(strings.ToLower(proc), filter) {
						filtered = append(filtered, w)
						break
					}
				}
			}
		}
		windows = filtered
	}

	return &ListWindowsResult{Windows: windows}, nil
}

func GetTabContents(ctx context.Context, windowID int, tabIndex int, limit int) (string, error) {
	// Always get history (full scrollback) - limit controls how much we return
	script := fmt.Sprintf(`
tell application "Terminal"
	set t to tab %d of window id %d
	return history of t
end tell
`, tabIndex, windowID)

	cmd := execCommand(ctx, "osascript", "-e", script)
	output, err := cmd.Output()
	if err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok {
			return "", fmt.Errorf("osascript failed: %s", string(exitErr.Stderr))
		}
		return "", fmt.Errorf("failed to execute osascript: %w", err)
	}

	// Remove trailing newline that osascript adds
	contents := string(output)
	if len(contents) > 0 && contents[len(contents)-1] == '\n' {
		contents = contents[:len(contents)-1]
	}

	// Apply limit if specified (return last N lines)
	if limit > 0 {
		lines := strings.Split(contents, "\n")
		if len(lines) > limit {
			lines = lines[len(lines)-limit:]
		}
		contents = strings.Join(lines, "\n")
	}

	return contents, nil
}

// Helper to parse window_id from tool arguments
func parseWindowID(args map[string]any) (int, error) {
	v, ok := args["window_id"]
	if !ok {
		return 0, fmt.Errorf("window_id is required")
	}

	switch val := v.(type) {
	case float64:
		return int(val), nil
	case int:
		return val, nil
	case string:
		return strconv.Atoi(val)
	default:
		return 0, fmt.Errorf("window_id must be a number")
	}
}

// Helper to parse tab_index from tool arguments (defaults to 1)
func parseTabIndex(args map[string]any) int {
	v, ok := args["tab_index"]
	if !ok {
		return 1
	}

	switch val := v.(type) {
	case float64:
		return int(val)
	case int:
		return val
	default:
		return 1
	}
}

// Helper to parse limit from tool arguments (defaults to 100)
func parseLimit(args map[string]any) int {
	v, ok := args["limit"]
	if !ok {
		return 100
	}

	switch val := v.(type) {
	case float64:
		return int(val)
	case int:
		return val
	default:
		return 100
	}
}

// Helper to parse filter from tool arguments (defaults to empty)
func parseFilter(args map[string]any) string {
	v, ok := args["filter"]
	if !ok {
		return ""
	}

	if val, ok := v.(string); ok {
		return val
	}
	return ""
}
