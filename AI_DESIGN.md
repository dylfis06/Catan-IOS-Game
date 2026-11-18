# AI design

## Information boundary

`AIPlayer.choose` accepts only `AIObservation`. This contains the bot's own resource hand and true score; public terrain, pieces, awards, bank supply, hand/development counts, scores, Knight counts; pending public offers; and legal direct actions. It contains no opponent resource identities, opponent development types, remaining deck order, or engine RNG state. Monopoly estimates use public production. Theft targets use public card counts. Easy decision noise derives from revision/player, independently of future engine dice.

Strategies never mutate a game. Every proposed action passes through the same transactional `GameEngine.apply` used by the human UI. Failed commands preserve the state and RNG. The iOS coordinator takes an immutable observation, computes off the main actor, and checks revision/session identity before applying it. Returning to the menu cancels further commits.

Production estimates accumulate in sorted vertex-ID order. This matters because Swift dictionaries randomize iteration order and floating-point addition is not associative. A regression test and 1,000 separate-process replay comparisons guard seed reproducibility.

## Easy

Uses production pips for opening sites, adds controlled decision noise, builds opportunistically, evaluates roads simply, chooses noisier robber targets, and accepts relatively generous trades. Discards have random variation. It is intended as an approachable opponent, not an illegal or resource-boosted player.

## Medium

Weights opening production by resource diversity and existing production scarcity. Chooses a build goal, retains useful resources when discarding, makes bank trades only toward a deficit, and evaluates short expansion routes with bounded graph search. Robber evaluation penalizes self-blocking and values damage to public leaders. Trade evaluation weighs the goal's missing resources and can counteroffer.

## Hard

Adds ore/grain and port value, longer bounded expansion search, exact prospective Longest Road calculations, immediate winning-build priorities, and a two-build economic horizon. Candidate builds and bank trades are evaluated by their resulting hand and expected production delay to a subsequent purchase. Trades avoid helping opponents with high public scores, except when the bot can obtain a stronger immediate winning opportunity.

Graph expansion is bounded to four added edges. Candidate direct actions are finite. Domestic proposals are limited to two per AI turn (the engine permits eight total) and counter chains to two. The simulation caps total actions; the iOS coordinator caps a consecutive bot batch. There is no hidden-information search or dice manipulation.

## Measured behavior and remaining work

The Windows 300-game mixed benchmark (seeds 10001–10300) produced Hard 153 wins, Medium 141, and Easy 6, with 300 seats for each difficulty and no stalls or illegal actions. Hard and Easy alternate seat positions; Medium occupies the third seat. These results support the intended gap from Easy, but do not establish that Hard is materially stronger than Medium. The separate 1,000-game mixed/configuration batch also completed without stalls or illegal actions. Raw results and source hashes are retained in `Docs/Validation`.

Hard has no Monte Carlo rollout engine, no full posterior belief model of opponent hands, and no detailed race-risk model. Its economic estimate is an approximation, not a complete multi-turn game-tree search. Additional tuning should evaluate inefficient trades, expansion races and overbuilding, using all seat permutations and paired layouts. Report failure rates separately from wins.

## Reproduction

```
swift test
swift run -c release hexfrontier-sim --games 1000 --seed 1
swift run -c release hexfrontier-sim --games 300 --seed 10001 --benchmark --output benchmark-results.json
```

The benchmark alternates Hard/Easy seat positions against Medium. JSON captures every result, not only wins. For a more rigorous comparison, extend the runner to all seat permutations and paired same-layout trials; do not infer a skill ordering from a small sample.
