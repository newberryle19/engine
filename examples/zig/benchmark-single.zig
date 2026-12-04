
const std = @import("std");
const pkmn = @import("pkmn");

const BATTLES: usize = 1_000_000;
const WARMUP: usize = 1_000;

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
        &.{
            .{
                .species = .Bulbasaur,
                .moves = &.{
                    .SleepPowder, .SwordsDance,
                    .RazorLeaf, .BodySlam,
                },
            },
            .{
                .species = .Charmander,
                .moves = &.{
                    .FireBlast, .FireSpin,
                    .Slash, .Counter,
                },
            },
            .{
                .species = .Squirtle,
                .moves = &.{
                    .Surf, .Blizzard,
                    .BodySlam, .Rest,
                },
            },
            .{
                .species = .Pikachu,
                .moves = &.{
                    .Thunderbolt, .ThunderWave,
                    .Surf, .SeismicToss,
                },
            },
            .{
                .species = .Rattata,
                .moves = &.{
                    .SuperFang, .BodySlam,
                    .Blizzard, .Thunderbolt,
                },
            },
            .{
                .species = .Pidgey,
                .moves = &.{
                    .DoubleEdge, .QuickAttack,
                    .WingAttack, .MirrorMove,
                },
            },
        },
        &.{
            .{
                .species = .Tauros,
                .moves = &.{
                    .BodySlam, .HyperBeam,
                    .Blizzard, .Earthquake,
                },
            },
            .{
                .species = .Chansey,
                .moves = &.{
                    .Reflect, .SeismicToss,
                    .SoftBoiled, .ThunderWave,
                },
            },
            .{
                .species = .Snorlax,
                .moves = &.{
                    .BodySlam, .Reflect,
                    .Rest, .IceBeam,
                },
            },
            .{
                .species = .Exeggutor,
                .moves = &.{
                    .SleepPowder, .Psychic,
                    .Explosion, .DoubleEdge,
                },
            },
            .{
                .species = .Starmie,
                .moves = &.{
                    .Recover, .ThunderWave,
                    .Blizzard, .Thunderbolt,
                },
            },
            .{
                .species = .Alakazam,
                .moves = &.{
                    .Psychic, .SeismicToss,
                    .ThunderWave, .Recover,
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

pub fn main(init: std.process.Init) !void {
    var prng: std.Random.DefaultPrng = .init(12345);
    const random = prng.random();

    var warmup_stats: Stats = .{};
    var stats: Stats = .{};

    std.debug.print(
        "Warming up with {d} battles...\n",
        .{WARMUP},
    );

    for (0..WARMUP) |_| {
        try simulate(random, &warmup_stats);
    }

    std.debug.print(
        "Simulating {d} battles...\n",
        .{BATTLES},
    );

    const start = std.Io.Clock.awake.now(init.io);

    for (0..BATTLES) |_| {
        try simulate(random, &stats);
    }

    const elapsed_ns =
        start.untilNow(init.io, .awake).toNanoseconds();

    const elapsed =
        @as(f64, @floatFromInt(elapsed_ns)) / 1e9;

    const battles =
        @as(f64, @floatFromInt(BATTLES));

    const turns =
        @as(f64, @floatFromInt(stats.turns));

    std.debug.print(
        "\n===== NATIVE BENCHMARK RESULTS =====\n",
        .{},
    );

    std.debug.print("Battles:       {d}\n", .{BATTLES});
    std.debug.print("Elapsed:       {d:.3} seconds\n", .{elapsed});
    std.debug.print("Battles/sec:   {d:.0}\n", .{battles / elapsed});
    std.debug.print("Turns/sec:     {d:.0}\n", .{turns / elapsed});
    std.debug.print("Average turns: {d:.2}\n", .{turns / battles});
    std.debug.print("Player 1 wins: {d}\n", .{stats.wins});
    std.debug.print("Player 2 wins: {d}\n", .{stats.losses});
    std.debug.print("Ties:          {d}\n", .{stats.ties});
    std.debug.print("Errors:        {d}\n", .{stats.errors});
}

