const fusion = @import("fusion_runtime");
const zimp = @import("zimp");
const std = @import("std");

const ProjectState = @This();

project: *fusion.Project,
/// Recooks loose assets as sources change. Null in pack mode, which runs
/// from the already-built pack and needs no sources.
watch_handle: ?*zimp.WatchHandle,

/// `shader_tools` holds `ZIMP_SLANGC`/`ZIMP_SPIRV_CROSS` from the editor's
/// environment. Only a loose project uses them; a pack needs no tools.
pub fn init(
    allocator: std.mem.Allocator,
    io: std.Io,
    root_path: []const u8,
    asset_source: fusion.AssetSource,
    shader_tools: zimp.ShaderToolchain.Settings,
) !ProjectState {
    const project = try allocator.create(fusion.Project);
    errdefer allocator.destroy(project);

    project.* = try fusion.openProject(allocator, io, .{ .root_path = root_path, .asset_source = asset_source });
    errdefer project.deinit(allocator, io);

    const watch_handle: ?*zimp.WatchHandle = switch (asset_source) {
        .loose => try watchLooseAssets(allocator, io, project, shader_tools),
        .pack => null,
    };
    errdefer if (watch_handle) |handle| project.stopWatchingAssets(handle);
    if (watch_handle) |handle| try handle.waitForInitialCook();

    return .{
        .project = project,
        .watch_handle = watch_handle,
    };
}

/// Starts the watcher with the shader tools `zimp cook` would select without
/// flags: the environment variable, else the executable on PATH. The editor
/// never changes its working directory, so relative paths resolve against the
/// directory it was launched from.
fn watchLooseAssets(
    allocator: std.mem.Allocator,
    io: std.Io,
    project: *fusion.Project,
    shader_tools: zimp.ShaderToolchain.Settings,
) !*zimp.WatchHandle {
    var tools = try zimp.ShaderToolchain.resolve(allocator, io, .{ .environment = shader_tools });
    defer tools.deinit(allocator);
    return project.watchAssetsWithOptions(allocator, io, .{ .tools = tools });
}

pub fn deinit(self: *ProjectState, allocator: std.mem.Allocator, io: std.Io) void {
    if (self.watch_handle) |handle| self.project.stopWatchingAssets(handle);
    self.project.deinit(allocator, io);
    allocator.destroy(self.project);
    self.* = undefined;
}
