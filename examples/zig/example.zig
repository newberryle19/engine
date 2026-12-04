
const std = @import("std");
const pkmn = @import("pkmn");
    
const Stats = struct {
    wins: usize = 0,
    losses: usize = 0,
    ties: usize = 0,
    errors: usize = 0,
    turns: usize = 0,
};


fn simulate(
    random: std.Random,
    stats: *Stats,
) !void {
    var choices: [pkmn.CHOICES_SIZE]pkmn.Choice = undefined;

    var battle = pkmn.gen1.helpers.Battle.init(
        random.int(u64),

        // Player 1
        &.{
            .{
                .species = .Tauros,
                .moves = &.{
                    .BodySlam,
                    .HyperBeam,
                    .Blizzard,
                    .Earthquake,
                },
            },
        },

        // Player 2
        &.{
            .{
                .species = .Snorlax,
                .moves = &.{
                    .BodySlam,
                    .Reflect,
                    .Rest,
                    .IceBeam,
                },
            },
        },
    );

    var options = pkmn.gen1.NULL;

    var c1: pkmn.Choice = .{};
    var c2: pkmn.Choice = .{};

    var result = try battle.update(c1, c2, &options);

    while (result.type == .None) {
        const n1 = battle.choices(
            .P1, result.p1, &choices
        );

        if (n1 == 0) {
            stats.errors += 1;
            stats.turns += battle.turn;
            return;
        }

        c1 = choices[random.uintLessThan(u8, n1)];

        const n2 = battle.choices(
            .P2, result.p2, &choices
        );

        if (n2 == 0) {
            stats.errors += 1;
            stats.turns += battle.turn;
            return;
        }

        c2 = choices[random.uintLessThan(u8, n2)];

        result = try battle.update(c1, c2, &options);
    }

    stats.turns += battle.turn;

    switch (result.type) {
        .Win => stats.wins += 1,
        .Lose => stats.losses += 1,
        .Tie => stats.ties += 1,
        else => stats.errors += 1,
    }
}



const BATCH_SIZE: usize = 10_000;

const WorkQueue = struct {
    next: std.atomic.Value(usize) = .init(0),
    total: usize,
    seed: u64,
};

fn worker(
    queue: *WorkQueue,
    output: *Stats,
) void {
    var stats: Stats = .{};

    while (true) {
        // Atomically claim the next batch.
        const start = queue.next.fetchAdd(
            BATCH_SIZE,
            .monotonic,
        );

        // Stop when all work has been claimed.
        if (start >= queue.total) {
            break;
        }

        const count = @min(
            BATCH_SIZE,
            queue.total - start,
        );

        // Assign a deterministic seed to each batch.
        const batch_id: u64 =
            @intCast(start / BATCH_SIZE);

        const batch_seed = queue.seed +%
            (batch_id *% 0x9E3779B97F4A7C15);

        var prng: std.Random.DefaultPrng =
            .init(batch_seed);

        const random = prng.random();

        // Process the entire batch locally.
        for (0..count) |_| {
            simulate(random, &stats) catch {
                stats.errors += 1;
            };
        }
    }

    output.* = stats;
}



pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const args = try init.minimal.args.toSlice(allocator);

    const workers: usize = if (args.len > 1)
        try std.fmt.parseUnsigned(usize, args[1], 10)
    else
        try std.Thread.getCpuCount();

    const battles: usize = if (args.len > 2)
        try std.fmt.parseUnsigned(usize, args[2], 10)
    else
        10_000_000;

    const seed: u64 = if (args.len > 3)
        try std.fmt.parseUnsigned(u64, args[3], 10)
    else
        12345;

    if (workers == 0 or battles == 0 or workers > battles) {
        return error.InvalidArguments;
    }

    const threads = try allocator.alloc(
        std.Thread,
        workers,
    );
    defer allocator.free(threads);

    const results = try allocator.alloc(
        Stats,
        workers,
    );
    defer allocator.free(results);

    var queue: WorkQueue = .{
        .total = battles,
        .seed = seed,
    };

    std.debug.print(
        "===== DYNAMIC PARALLEL BENCHMARK =====\n",
        .{},
    );

    std.debug.print("Workers:       {d}\n", .{workers});
    std.debug.print("Battles:       {d}\n", .{battles});
    std.debug.print("Seed:          {d}\n", .{seed});
    std.debug.print("Batch size:    {d}\n", .{BATCH_SIZE});

    // Warmup uses a separate queue.
    var warmup_queue: WorkQueue = .{
        .total = 1000,
        .seed = seed,
    };

    var warmup_stats: Stats = .{};
    worker(&warmup_queue, &warmup_stats);

    std.debug.print("Starting simulation...\n\n", .{});

    const start = std.Io.Clock.awake.now(init.io);

    var spawned: usize = 0;

    errdefer {
        for (threads[0..spawned]) |thread| {
            thread.join();
        }
    }

    // Start all workers with the same shared queue.
    for (0..workers) |i| {
        threads[i] = try std.Thread.spawn(
            .{},
            worker,
            .{
                &queue,
                &results[i],
            },
        );

        spawned += 1;
    }

    // Wait for all workers to finish.
    for (threads) |thread| {
        thread.join();
    }

    spawned = 0;

    const elapsed_ns =
        start.untilNow(init.io, .awake).toNanoseconds();

    var stats: Stats = .{};

    std.debug.print(
        "===== WORKER DISTRIBUTION =====\n",
        .{},
    );

    for (results, 0..) |result, i| {
        const completed =
            result.wins +
            result.losses +
            result.ties +
            result.errors;

        std.debug.print(
            "Worker {d}: {d} battles\n",
            .{ i + 1, completed },
        );

        stats.wins += result.wins;
        stats.losses += result.losses;
        stats.ties += result.ties;
        stats.errors += result.errors;
        stats.turns += result.turns;
    }

    const completed =
        stats.wins +
        stats.losses +
        stats.ties +
        stats.errors;

    if (completed != battles) {
        return error.IncorrectBattleCount;
    }

    const elapsed =
        @as(f64, @floatFromInt(elapsed_ns)) / 1e9;

    const battle_count =
        @as(f64, @floatFromInt(battles));

    const turn_count =
        @as(f64, @floatFromInt(stats.turns));

    const throughput = battle_count / elapsed;

    const baseline: f64 = 132452.0;
    const static_baseline: f64 = 1166890.0;

    const speedup = throughput / baseline;

    const efficiency = speedup /
        @as(f64, @floatFromInt(workers)) * 100.0;

    const static_improvement =
        (throughput / static_baseline - 1.0) * 100.0;

    std.debug.print(
        "\n===== DYNAMIC BENCHMARK RESULTS =====\n",
        .{},
    );

    std.debug.print("Workers:       {d}\n", .{workers});
    std.debug.print("Battles:       {d}\n", .{completed});
    std.debug.print("Elapsed:       {d:.3} seconds\n", .{elapsed});
    std.debug.print("Battles/sec:   {d:.0}\n", .{throughput});
    std.debug.print("Turns/sec:     {d:.0}\n", .{turn_count / elapsed});
    std.debug.print("Average turns: {d:.2}\n", .{turn_count / battle_count});

    std.debug.print("Player 1 wins: {d}\n", .{stats.wins});
    std.debug.print("Player 2 wins: {d}\n", .{stats.losses});
    std.debug.print("Ties:          {d}\n", .{stats.ties});
    std.debug.print("Errors:        {d}\n", .{stats.errors});

    std.debug.print("Speedup:       {d:.2}x\n", .{speedup});
    std.debug.print("Efficiency:    {d:.2}%\n", .{efficiency});

    std.debug.print(
        "Vs static:     {d:.2}%\n",
        .{static_improvement},
    );
}
