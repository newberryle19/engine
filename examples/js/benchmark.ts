import {Generations} from '@pkmn/data';
import {Dex} from '@pkmn/dex';
import {Battle, Choice, Log, Lookup, Result, initialize} from '@pkmn/engine';
import {Team} from '@pkmn/sets';

// @pkmn/engine does not export the PSRNG - PRNG from @pkmn/sim can be used if
// absolutely necessary, but instead an RNG optimized for JS should be used -
// here we're using a Mulberry32 RNG variant
// See also: https://github.com/bryc/code/blob/master/jshash/PRNGs.md
class Random {
  seed: number;

  // Slightly more sophisticated than https://xkcd.com/221/ because its output
  // from a FNV-1a hash, but in production one should really be seeding with
  // crypto.getRandomBytes() or similar
  constructor(seed = 0x27d4eb2d) {
    this.seed = seed;
  }

  // https://gist.github.com/tommyettinger/46a874533244883189143505d203312c
  next(max: number) {
    let z = (this.seed += 0x6d2b79f5 | 0);
    z = Math.imul(z ^ (z >>> 15), z | 1);
    z = z ^ (z + Math.imul(z ^ (z >>> 7), z | 61));
    z = (z ^ (z >>> 14)) >>> 0;
    const n = z / 0x100000000;
    // A more general next implementation would return n, but since we need it
    // only for making choices we can instead specialize the function to return
    // a number between [0, max)
    return Math.floor(n * max);
  }
}

// By adding a dependency on @pkmn/sets we can define our two example teams with
// Pokémon Showdown's packed format which can then be parsed into PokemonSet[].
// We could read this data in from a file (which even works with Parcel due to
// magic!), but for the sake of having an example that works without too much
// hairiness in both Node and the browser we inline these teams instead
const P1 = Team.unpack(
  'Fushigidane|Bulbasaur||-|SleepPowder,SwordsDance,RazorLeaf,BodySlam|||||||]' +
  'Hitokage|Charmander||-|FireBlast,FireSpin,Slash,Counter|||||||]' +
  'Zenigame|Squirtle||-|Surf,Blizzard,BodySlam,Rest|||||||]' +
  'Pikachuu|Pikachu||-|Thunderbolt,ThunderWave,Surf,SeismicToss|||||||]' +
  'Koratta|Rattata||-|SuperFang,BodySlam,Blizzard,Thunderbolt|||||||]' +
  'Poppo|Pidgey||-|DoubleEdge,QuickAttack,WingAttack,MirrorMove|||||||', Dex
)!.team;

const P2 = Team.unpack(
  'Kentarosu|Tauros||-|BodySlam,HyperBeam,Blizzard,Earthquake|||||||]' +
  'Rakkii|Chansey||-|Reflect,SeismicToss,SoftBoiled,ThunderWave|||||||]' +
  'Kabigon|Snorlax||-|BodySlam,Reflect,Rest,IceBeam|||||||]' +
  'Nasshii|Exeggutor||-|SleepPowder,Psychic,Explosion,DoubleEdge|||||||]' +
  'Sutaamii|Starmie||-|Recover,ThunderWave,Blizzard,Thunderbolt|||||||]' +
  'Fuudin|Alakazam||-|Psychic,SeismicToss,ThunderWave,Recover|||||||', Dex
)!.team;

// Enabling logging means we are required to pass names for our players. NB:
// Logging still will not actually take place unless we also build with -Dlog!
// If we don't run:
//
//   npx install-pkmn-engine --options='-Dshowdown -Dlog'
//
// beforehand then we will simply run this example with the default
// configuration (-Dshowdown) and not receive any protocol log messages.
// Similarly, `showdown: true` here only works because the default configuration
// opts into Pokémon Showdown compatibility mode - if we change around our
// configuration we will need to change this initialization option as well
const gens = new Generations(Dex);
const gen = gens.get(1);
const options = {
  p1: {name: 'Player A', team: P1},
  p2: {name: 'Player B', team: P2},
  seed: [1, 2, 3, 4],
  showdown: true,
  log: false,
};

// See below - we can't access Battle until after initialize has been called

const BATTLES = 1000000;
const WARMUP = 1000;

const random = new Random();

const choose = (choices: Choice[]) =>
    choices[random.next(choices.length)];

function simulate() {
    const battle = Battle.create(gen, {
        ...options,
        seed: [
            random.next(65536),
            random.next(65536),
            random.next(65536),
            random.next(65536)
        ],
        log: false
    });

    let c1 = Choice.pass;
    let c2 = Choice.pass;
    let result: Result;

    while (!(result = battle.update(c1, c2)).type) {
        c1 = choose(battle.choices('p1', result));
        c2 = choose(battle.choices('p2', result));
    }

    return {
        result: result.type,
        turns: battle.turn
    };
}

// Warm up the runtime
console.log(`Warming up with ${WARMUP} battles...`);

for (let i = 0; i < WARMUP; i++) {
    simulate();
}

let wins = 0;
let losses = 0;
let ties = 0;
let errors = 0;
let turns = 0;

console.log(`Simulating ${BATTLES.toLocaleString()} battles...`);

const start = performance.now();

for (let i = 0; i < BATTLES; i++) {
    const battle = simulate();

    turns += battle.turns;

    switch (battle.result) {
        case 'win': wins++; break;
        case 'lose': losses++; break;
        case 'tie': ties++; break;
        default: errors++; break;
    }
}

const elapsed = (performance.now() - start) / 1000;

console.log('\n===== BENCHMARK RESULTS =====');
console.log(`Battles:       ${BATTLES.toLocaleString()}`);
console.log(`Elapsed:       ${elapsed.toFixed(3)} seconds`);
console.log(`Battles/sec:   ${Math.round(BATTLES / elapsed).toLocaleString()}`);
console.log(`Turns/sec:     ${Math.round(turns / elapsed).toLocaleString()}`);
console.log(`Average turns: ${(turns / BATTLES).toFixed(2)}`);
console.log(`Player 1 wins: ${wins}`);
console.log(`Player 2 wins: ${losses}`);
console.log(`Ties:          ${ties}`);
console.log(`Errors:        ${errors}`);
