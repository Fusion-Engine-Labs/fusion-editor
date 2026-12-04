const builtin = @import("builtin");
const std = @import("std");
const zimp = @import("zimp");

const EditorApplication = @import("editor/application.zig");
const ConsoleLog = @import("editor/console_log.zig");
const actions = @import("actions/root.zig");
const log = @import("utilities/log.zig");
const cli = @import("cli/root.zig");

/// Routes every `std.log` message to the Console panel as well as stderr.
pub const std_options: std.Options = .{
    .logFn = ConsoleLog.logFn,
};

inline fn allocator(gpa: std.mem.Allocator) std.mem.Allocator {
    if (builtin.mode == .Debug) {
        return gpa;
    }

    return std.heap.smp_allocator;
}

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const options = cli.parse(args) catch |err| {
        log.err("Invalid editor arguments: {}", .{err});
        return;
    };

    const project_root = try cli.absoluteProjectRoot(init.gpa, init.io, options.root_path);
    defer init.gpa.free(project_root);

    if (options.create_project) {
        const sdk_path = if (options.sdk_path) |path| try cli.absoluteProjectRoot(init.gpa, init.io, path) else null;
        defer if (sdk_path) |path| init.gpa.free(path);

        actions.createProject(init.gpa, init.io, project_root, .{
            .name = options.project_name,
            .sdk = if (sdk_path) |path| .{ .path = path } else actions.template.default_sdk,
        }) catch |err| log.err("Failed to create project: {}", .{err});
        return;
    }

    // ZIMP_SLANGC and ZIMP_SPIRV_CROSS, as for `zimp cook`. The settings
    // borrow `init.environ_map`, which lives until exit.
    const shader_tools = zimp.ShaderToolchain.Settings.fromEnviron(init.environ_map);

    var editor_application = EditorApplication.init(init.gpa, init.io, project_root, options.asset_source, shader_tools) catch |err| {
        log.err("Failed to initialize editor: {}", .{err});
        return;
    };
    defer editor_application.deinit();

    editor_application.run() catch |err| log.err("Editor failed: {}", .{err});
}

test {
    _ = @import("actions/root.zig");
    _ = @import("cli/root.zig");
    _ = @import("editor_camera.zig");
    _ = @import("editor/application.zig");
    _ = @import("state/play_state.zig");
    _ = @import("ui/console.zig");
    _ = @import("ui/scene_input.zig");
    _ = @import("platform/native_file_dialog.zig");
    _ = @import("ui/viewport.zig");
    _ = @import("viewport_target.zig");
}
