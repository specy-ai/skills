<!-- START doctoc generated TOC please keep comment here to allow auto update -->
<!-- DON'T EDIT THIS SECTION, INSTEAD RE-RUN doctoc TO UPDATE -->
**Table of Contents**

- [Synthetic-data scenario metamodel](#synthetic-data-scenario-metamodel)
  - [Convention](#convention)
  - [Position in the Specy stack](#position-in-the-specy-stack)
  - [Scenario](#scenario)
  - [Population](#population)
    - [Count population](#count-population)
    - [Per population](#per-population)
    - [Clock](#clock)
  - [Outcome](#outcome)
    - [Curve](#curve)
    - [Total](#total)
    - [Share](#share)
    - [Mix](#mix)
    - [Rate](#rate)
    - [Rollup](#rollup)
  - [Dot-path](#dot-path)
  - [Given](#given)
  - [Pin](#pin)
    - [A pin among the populations](#a-pin-among-the-populations)
    - [What is fixed and what is drawn](#what-is-fixed-and-what-is-drawn)
    - [Contradictions](#contradictions)
  - [Copy](#copy)
    - [Projection](#projection)
    - [Re-entry](#re-entry)
    - [Drift](#drift)
    - [Same values](#same-values)
    - [Codes](#codes)
  - [Vocabulary](#vocabulary)
  - [Typed values](#typed-values)
  - [Distributions](#distributions)
  - [Options](#options)
  - [The domain's behaviour in the data](#the-domains-behaviour-in-the-data)
  - [Storage formats](#storage-formats)
    - [From clause to key](#from-clause-to-key)
    - [Rules of the document](#rules-of-the-document)
    - [YAML](#yaml)
    - [Editors](#editors)
    - [What conversion does not keep](#what-conversion-does-not-keep)
  - [Conflicts](#conflicts)
  - [Requirement Traceability](#requirement-traceability)
  - [What the certificate proves](#what-the-certificate-proves)
    - [Plausibility](#plausibility)

<!-- END doctoc generated TOC please keep comment here to allow auto update -->




# Synthetic-data scenario metamodel

This file defines the metamodel of a **synthetic-data scenario**: a declaration of what a generated data set must *add up to* for a given domain model. A scenario is written in a `.synth` file against one `.domain` file. The `synthy` tool reads both, generates rows that satisfy both, and certifies the result with questions re-verified in SQL.

A domain model says what exists and which rules hold: an `Order` has a `totalAmount`, a `Payment` has a `method`, an order's lifecycle goes `draft → confirmed → shipped → delivered`. It never says how many orders there are, how revenue moves month to month, or what share pays by card. Those are **outcomes**, and they belong to the scenario. The split is deliberate: the model stays a statement about the business, the scenario a statement about one data set, and the same model serves many scenarios.

The vocabulary avoids the word *aggregate*, which the domain language reserves for the DDD construct. A scenario speaks of **populations**, **outcomes** (curve, total, share, mix, rate, rollup), **givens**, **pins**, **copies**, **vocabulary**, **distributions** and **options**.

## Convention

A scenario carries a name, a description, a **satisfies** list (zero or more system requirement identifiers), and the two provenance links `domain-source` (mandatory) and `requirements-source` (optional). Every outcome may carry a name, a description and a `satisfies` list of its own. These attributes follow the convention of the domain metamodel (see DOMAIN-METAMODEL.md, Convention) and are not repeated in each definition below.

Every domain element a scenario names is a **reference** into the `.domain` named by `domain-source`, written as a dot-path (`Order.totalAmount.amount`). A scenario never restates the model: it declares no field, no type, no state. A name that does not resolve in the model is an error at edit time, before any row exists.

Concrete syntax is given with each concept; the normative grammar is `src/grammars/synth.ebnf`, and its semantic rules are listed at the foot of that file with the conflict code each one raises.

## Position in the Specy stack

Specy verifies a domain model in three loops: the model parses, the model is consistent with its requirements, the code built from the model passes its tests. The scenario adds a **fourth loop**: data that conforms to the model and to a declared business picture exists, and a certificate proves it. The proof does not rest on the generator's word. The generator writes down, from the declarations, every fact the data must satisfy; a separate verifier turns each fact into a SQL question and runs it on an engine that shares no code with the generator.

The scenario is downstream of the domain model and reads its requirements through the `satisfies` lists: an outcome that states a business figure ("H1 revenue is 1.28 M") can name the requirement that states it, so a passing certificate is evidence for that requirement. A scenario never references architecture elements, and nothing upstream references a scenario.

Relations:
- 1..1 "written against" relation with a domain model (`domain-source`)
- 0..1 "traces to" relation with a requirement set (`requirements-source`)

## Scenario

The root concept: one scenario per `.synth` file. It names the model it is written against, fixes the three knobs that make a run reproducible, and holds the populations, outcomes, givens, pins, copies, vocabulary, distributions and options.

- **seed** — every random stream of the generator derives from it. Same seed, same files: same bytes, in the CLI and in the browser.
- **horizon** — the time window every clock falls in, `[from, to)`. Without it the generator uses the calendar year 2024 and says so (SYN-W004).
- **as-of** — the instant at which the snapshot tables are observed: a state machine's walk is cut there, so an order whose delivery would happen after `as-of` is still `shipped`. Defaults to the horizon's end.

```
scenario OrdersH1_2025 :: "Six months of e-commerce orders" {
    domain-source "orders.domain"
    requirements-source "orders.sysreq"
    seed 42
    horizon 2025-01-01 .. 2025-07-01
    as-of 2025-07-01T00:00:00Z

    populations { … }
    outcomes { … }
    givens { … }
    pins { … }
    copies { … }
    vocabulary { … }
    distributions { … }
    options { … }
}
```

The header clauses come in this fixed order, like the slots of a domain definition; `satisfies` comes first inside the braces, as in every Specy body.

Relations:
- 1..n "has" relation with populations
- 0..n "has" relation with outcomes
- 0..n "has" relation with givens
- 0..n "has" relation with pins
- 0..n "has" relation with copies
- 0..1 "has" relation with a vocabulary
- 0..n "has" relation with distributions
- 0..1 "has" relation with options

## Population

A population says how many rows of a **row source** exist. A row source is an entity, an aggregate (its root), a read-only entity or a value type used as a table of its own (an `OrderLine` with its own rows, say). Each row source has at most one population (SYN-E002); a row source with neither a population nor a given is not generated, and a reference pointing at it has nothing to point to (SYN-E003).

```
populations {
    Customer  count 200
    Product   count 60
    Order     count 1200
    OrderLine per Order 1..5
    Payment   per Order exactly 1
}
```

### Count population

A fixed number of rows: `Customer count 200`. Curves, totals and per-period rates need a count population: they distribute a declared figure over rows the scenario itself sizes (SYN-E011).

`since` widens the window the rows' clocks fall in: `Customer count 300 since 2023-01-01` places the customers from that date to the horizon's end, so most of them existed before the quarter the scenario describes. It is a date before the horizon's end, and it does not apply to a clock an outcome places in periods (SYN-E010).

### Per population

Rows per parent row: `OrderLine per Order 1..5` draws, for each order, a number of lines in `[1, 5]`; `Payment per Order exactly 1` makes exactly one. The parent must have a population or a given (SYN-E003), the range must be finite, and it must fit the cardinality the domain declares on the parent's reference — a `lines : OrderLine 1..N` reference cannot be served by `per Order 0..5` (SYN-E003). The child's foreign key to the parent is set by the generator; the child's clock, when it has one, follows the parent's.

### Clock

The date or datetime field that places a row in time, so that curves and per-period rates can bucket it. `Order count 1200 clock placedAt` names it; when omitted the generator infers it from the start transition of the state machine (the field set by the operation that leaves `[*]`), or from the first datetime field, and reports which. A clock must be a `date` or `datetime` field of the row source itself (SYN-E006). One time axis per row source: a curve `by` another field than the declared clock is refused (SYN-E006).

Relations:
- 1..1 "sizes" relation with a row source of the domain model
- 0..1 "per" relation with a parent row source
- 0..1 "placed in time by" relation with a date or datetime field of the row source

## Outcome

An outcome is a figure the generated data must reproduce exactly. There are six kinds. Each pins one column of one row source's own table, from a declaration the certificate re-verifies. Outcomes bend the data; the domain's invariants never bend: when both cannot hold — a monthly revenue that 200 orders of at most 100 cannot reach — the generator refuses with a conflict stating the arithmetic, instead of producing data that silently violates one of them.

An outcome may carry a camelCase **name** (used in the certificate), a description, and a `satisfies` list naming the requirements that state the figure.

```
outcomes {
    curve monthlyRevenue Order.totalAmount.amount by Order.placedAt per month { … }
    total Order.totalAmount.amount = 1280000 satisfies [REQ-FIN-002]
    share Payment.method { creditCard: 60%  paypal: 30%  bankTransfer: 10% }
    mix Order.OrderLifecycle { delivered: 72%  shipped: 6%  confirmed: 8%  draft: 4%  cancelled: 10% }
    rate Product.available = true : 90%
    rollup Order.totalAmount.amount from OrderLine.total.amount
}
```

Proportions are written as fractions or percentages; `0.72` and `72%` are the same number. One pin per column, one period axis per row source, one mix per row source (SYN-E012).

Relations:
- 1..1 "pins" relation with a column of a row source's table (through a dot-path)
- 0..n "satisfies" relation with system requirements

### Curve

`SUM(measure)` per period of a clock equals the declared value for each period, exactly, in the measure's own unit: `180000` on a decimal amount is 180 000.00, never cents. The certificate compares sums in integer units of the last decimal (`decimals`, 2 by default) so the comparison is exact.

```
curve monthlyRevenue Order.totalAmount.amount by Order.placedAt per month alpha 1.5 {
    2025-01: 180000
    2025-02: 195000 over 220 rows
    …
}
```

- **measure** — a numeric field of the row source's own table (`int`, `integer`, `long`, `decimal`).
- **by** — a date or datetime field of the same row source, or of its `per` parent.
  - **Own field.** The first outcome keyed by a field of the row source makes that field its clock, unless a population declares one.
  - **Second axis.** An outcome keyed by another date field opens a second time axis. That field must be one the walk does not set, and its values are placed in the declared periods (SYN-E006).
  - **Parent's field.** Keyed by the parent's field (`curve Payment.amount.amount by Order.placedAt per month`), each period holds the children of the parents placed in it, so a `per` population can carry a curve.
- **period** — `day`, `week`, `month`, `quarter` or `year`. Keys are written in the period's shape: `2025-01-15`, `2025-W03`, `2025-01`, `2025-Q1`, `2025` (SYN-E010); each key must intersect the horizon (SYN-E010).
- **over n rows** — pins the row count of a period; given for every period or for none, the counts summing to the population's count (SYN-E011). Without it, rows follow the values proportionally. A curve keyed by the parent's field declares no counts: its periods hold the rows the parents' periods give them (SYN-E011).
- **alpha** — the Dirichlet concentration of the split of a period's value over its rows: lower is more skewed. Defaults to the scenario's `alpha` option, then 2.

The generator splits each period's value over its rows in integer units, respects the measure's declared bounds (`min(0)`, `range(…)`) and refuses when the bounds and the value cannot meet: `n rows × min > value` or `n rows × max < value` (SYN-E011, with the arithmetic).

### Total

`SUM(measure)` over the whole population equals the declared value.

```
total Order.totalAmount.amount = 1280000 alpha 2 :: "H1 revenue" satisfies [REQ-FIN-002]
```

Same measure and bound rules as a curve, without a time axis. A total and a curve cannot pin the same measure (SYN-E012).

### Share

The fraction of rows carrying each member of an enum field, or each truth value of a boolean field. Counts are made exact by largest remainder; the fractions must sum to 1 (SYN-E007). A member left out has share 0.

```
share Payment.method {
    creditCard:   60%
    paypal:       30%
    bankTransfer: 10%
}
share Product.available { true: 90%  false: 10% }
```

The members are references into the enum behind the dimension: `visa` is red when `PaymentMethod` has no such member. A boolean dimension takes `true` and `false`. A column driven by a state machine (the `status` field whose members are the machine's states) is not shared; it is mixed (SYN-E009).

With **given**, the split depends on another column of the same rows: one split per value of that column, each exact over the rows that carry the value.

```
share Payment.method given Payment.status {
    captured: { creditCard: 70%  paypal: 30% }
    refunded: { bankTransfer: 100% }
}
```

- **What it may be given.** The given column is the state (set by the walk) or a column another share without `given` sets: it must be known before this split is drawn (SYN-E012). A share cannot be given its own dimension (SYN-E012).
- **Keys and splits.** Keys are values of the given column, and each split sums to 1 (SYN-E007).
- **Unlisted values.** Rows whose value is not listed are left to the generator.
- **Mixing forms.** With `given` every entry is a split; without it, none is (SYN-E007).

### Mix

The fraction of rows whose state-machine walk ends in each state, observed at `as-of`. `Order` names the entity's first machine; `Order.OrderLifecycle` names one.

```
mix Order.OrderLifecycle {
    delivered: 72%
    shipped:    6%
    confirmed:  8%
    draft:      4%
    cancelled: 10%
}
```

The states are references into that machine; each must be reachable from `[*]` through the declared transitions (SYN-E008), and the fractions sum to 1 (SYN-E008). The generator walks each row from `[*]` to its final state along declared transitions, with the dwell per transition taken from `options.dwell`, and writes the timestamps the operations set (`confirmedAt`, `shippedAt`, …) along the way. The state column is the enum field whose members match the states (by name, or case-insensitively); when no field covers them, a synthetic `_state` column carries the final state and the generator says so (SYN-W006).

### Rate

The fraction of rows satisfying a predicate, over the population or per period.

A predicate is made of atoms over enum and boolean columns of one row source (SYN-E009):
- `Entity.booleanField`, or `Entity.booleanField = false`;
- `Entity.enumField = member` or `!= member`.

Atoms combine with `and`, `or`, `not` and parentheses. `or` binds loosest, then `and`, then `not`.

```
rate Product.available = true : 90%
rate expressPaid Invoice.express and Invoice.status = paid : 25%
rate Customer.status != closed and not (Customer.vip or Customer.channel = web) : 40%
rate Order.channel = web by Order.placedAt per month {
    2025-01: 12%
    2025-02:  9%
}
```

- **Atoms.** On a boolean field the comparison is optional and defaults to `true`. On an enum field it is mandatory and names a member of that enum (SYN-E009).
- **Fractions** lie in `[0, 1]` (SYN-E009).
- **The split.** The rate is split exactly: the declared share of rows takes a combination of the columns' values that makes the predicate true, and the rest a combination that makes it false. Each draw is uniform among the combinations the row's fixed values allow: its state, and a value a walked precondition pinned.
- **State columns.** A column a state machine drives may be read by a compound predicate, never set. A rate on that column alone is a mix (SYN-E009).
- **Per period.** A per-period rate is keyed like a curve: by a date field of the row source (a count population then), or by its `per` parent's. Outcomes on one axis agree on the period (SYN-E011, SYN-E012).

`.synth` writes the predicate as an expression; JSON and YAML write it as a string in one spelling: single spaces, parentheses only where an `or` sits under an `and` or a `not`.

### Rollup

A parent measure equals the sum of a child measure over the child's rows: `Order.totalAmount.amount = Σ OrderLine.total.amount` for each order.

```
rollup Order.totalAmount.amount from OrderLine.total.amount
```

Both measures are numeric fields of their own tables; the child must be declared `per` the parent (SYN-E013). When the parent measure is also pinned by a curve or a total, the generator splits each parent's amount over its children; otherwise the parent's amount is derived from the children. A rollup that the domain already states as an invariant (`totalAmount.amount = sum(lines.total.amount)`) is applied whether or not the scenario declares it.

## Dot-path

A dot-path names a column of the domain model, starting from a row source and descending member by member: `Order.totalAmount.amount`.

- The **root** resolves to a row source: an entity, an aggregate, a read-only entity or a value type.
- A step after a row source resolves to its identity, one of its fields, one of its references, or one of its state machines (the last only in a mix).
- A step after a value-typed field resolves to a field of the value type: `totalAmount : Money` opens `amount` and `currency`. The column stays on the root's table, flattened as `totalAmount_amount`.
- A step after a reference, or after an entity-typed field, resolves to a member of the target — but the path then **leaves the root's table**, and an outcome must pin a column of its own table (SYN-E006). `Order.customer.status` is a valid name of a column of `Customer`; it is not a column of `Order`. Declare the outcome on `Customer`, or use a rollup.
- Enum members and states are named where they belong — in share and rate entries, in mix entries — and resolve against the enum or machine the path led to.

The editor computes the candidates of each step from the previous one, so completion after `Order.totalAmount.` offers `amount` and `currency`, and an unknown name says what it was checked against and the closest match.

## Given

Reference data supplied rather than generated: a product catalogue, a country list, master data owned elsewhere (a **read-only entity** is the usual candidate), or the instances of an `enum X of ValueType`. A given names what it supplies and one source of rows: inline, a CSV file or a JSON file next to the scenario. A row source has at most one given (SYN-E014); when it also has a count population, the count must equal the number of rows given, and a given entity is never `per` a parent: the rows carry their parent's key instead (SYN-E014).

```
givens {
    Product csv "catalogue.csv" :: "the back office's export" {
        name          from "title"
        price.amount  from "price_eur"
        stockQuantity from "stock"
    }
    Country rows [
        { code: "FR", name: "France" }
        { code: "DE", name: "Germany" }
    ]
}
```

- **Popularity.** A Zipf hint on a reference to given rows ranks them in the file's order: put the best sellers first.
- **Columns.** A given is read against the table the row source would have if it were generated. Each column takes its values from the file column the block after the source maps to it (`<path> from "<header>"`), else from a file column spelled like its path (`price.amount`) or its table column (`price_amount`), else from nested objects in JSON rows. A reference reads its key from a column named after it (`customer`, `customerId`, `customer_id`). A file column nothing reads is a warning (SYN-W014).
- **Give and generate.** The columns a given does not supply are generated as for any row: the identity, a clock, a reference, the fields a word list or a distribution shapes. A field with a declared `default` takes it. Outcomes may set those columns; an outcome that would set a supplied column is refused (SYN-E014). Rows of an entity with a state machine are not walked: the given must supply the state (SYN-E023), and a mix cannot apply to them.
- **Checked like generated rows.** Each cell is coerced to its column's type (yes and no as back offices export them: `true`/`false`, `1`/`0`, `oui`/`non`, `ja`/`nein`, `sí`/`no`…) and checked against the model: type, bound, length, pattern, enum member, temporal constraint, required, unique, the identity, the row's own invariants, a state of the machine. A problem is SYN-E023 with the file and the row (a CSV's line numbers count the header as line 1). An empty cell is a null. A list in a CSV cell is JSON (`["a","b"]`) or values joined by `|`.
- **Unchanged.** What a given supplies is never changed, and the certificate asks so: a hard question compares every supplied column of every row with the table.
- **Enum instances.** A given for `enum Currencies of Currency` supplies the values of the value type; each row's code field (the field marked `code`) names the member it is. A field typed by the value type then holds one of those instances. Without a given, the instances are one per member, the code being the member and the other fields generated once. A member without a given instance is a warning (SYN-W015); a value type without a code field cannot be given (SYN-E023).

Relations:
- 1..1 "supplies" relation with a row source of the domain model, or with an enum of a value type

## Pin

A **pin** is one individual the scenario states: a named row, with the values, links and history the author fixes, among the rows the generator draws around it. It is what a story is made of: the customer it follows, that customer's order, the line of that order the story is about. A pin is a given that is not a table: a given supplies many rows of reference data, all columns from a file; a pin states one row inline, only the slots that matter to the story, and adds what a given cannot say, its links to other pins and its history. The generator reads a pin's values as it reads a given row (each value checked against the model, the same coercions), completes what the pin does not state as "What is fixed and what is drawn" says, and then keeps the pin fixed.

The examples of this section and the next use a fictional shop in three bounded contexts. **Catalogue** owns `Product` (identity `id : uuid`; fields `name : string`, `price : Money`, `available : boolean`, `stock : int`). **Storefront** holds `ListedProduct`, a read-only entity `sourced-from Catalogue`, `synced-via asynchronous-projection`, `projected-by CatalogueFeed` (identity `sku : string`; fields `title : string`, `price : decimal`), and `PriceTag`, an entity its staff type in by hand from the catalogue (fields `label : string`, `amount : decimal`, `catalogueRef : string optional`, `printedAt : datetime`). **Sales** owns `Customer` and the `Order` aggregate with its `OrderLine` lines, as in the orders example.

A scenario never holds data about real people, pins included: the names, identities and values a pin states are invented, as the generator's are.

```
pins {
    regular = Customer label "A returning customer" :: "the customer the story follows" {
        name   = "Sample customer"
        status = active
    }
    first = Order label "The first order" {
        customer -> regular
        totalAmount = { amount: 47.80, currency: "EUR" }
        history {
            draft     at 2025-06-02T10:00:00Z
            confirmed at 2025-06-02T10:05:00Z
            delivered at 2025-06-05T16:00:00Z
        }
        note shippingAddress "address checked by phone" "the customer confirmed it on 2 June"
    }
    lamps = OrderLine in first.lines {
        quantity     = 2
        productPrice = { amount: 23.90, currency: "EUR" }
    }
    lamp = Product id "b6f0c1e2-2f0d-4c55-9d9e-6a1f3f5b7c11" label "Brass desk lamp" {
        name = "Brass desk lamp"
        available = true
    }
}
```

- **Key.** A pin is named by its key (`regular`), unique in the scenario, and never `none`. The key is the handle other pins and the scenario use; it is not data. The generation writes the pin's `label` as the individual's `$label`; a pin of a value type, which the generation holds as a plain element of its owner's collection, has no `$label`, and its label is the author's handle only.
- **Identity.** `id` is optional. Without it the identity is drawn, as for any row of the class, and stays the same for the same seed; with it, the identity is the one given, of the identity's type: a text or a number, a value-typed identity as its compact text. Two pins of one class never share an identity (SYN-E027). A value type has no identity to give: a pin of one has no `id` (SYN-E027).
- **Class.** The entity, aggregate or read-only entity the pin is an instance of, by its name, as the populations name it. A pin of a value type held as a row source of its own (an `OrderLine` with its own rows) is an element of its owner's collection and needs `in` (below).
- **Values.** `path = value` fixes a slot or a member of a value (`totalAmount.amount = 47.80`), in the spelling a given row uses: a text in quotes, a number, `true`/`false`, a date `2025-06-02`, an instant with its offset, an enum member by its name, a value as `{ member: value, … }`, a list as `[ … ]`, `none` for an absent optional value (`null` is read too). A member named `none` is written in quotes. A value is checked against the model as a given cell is: its type and enum membership (SYN-E027 when it does not fit), its bounds, length and pattern (SYN-W018 when it breaks them; see Contradictions). A reference is not fixed with `=` but linked with `->`.
- **Links.** `reference -> key` points a reference at another pin; `-> none` leaves it empty; `-> [a, b]` sets a reference that allows several. A link may name a pin declared later in the block. A reference the pin does not link is drawn by the generator's usual rules, and may land on a pin. A reference to a read-only entity read by synchronous query, which keeps no rows, points at a pin of its source, the entity the scenario's copy of it names (`entry -> lamp` with `CatalogueEntry from Product`).
- **A value taken from another pin.** `loyaltyCode = regular.loyaltyCode` reads the value another pin holds (a pin key followed by a slot path of its class, of the same type). The two stay equal by construction, and the generation records the pair as a same value. `:: "…"` after it describes that pair (`loyaltyCode = regular.loyaltyCode :: "the card the regular passed on"`); on a value the pin states itself, a description is refused (SYN-E027). Either side may be an identity, named by the field the model declares as the identity, as a same value's may (GENERATION-METAMODEL.md, Same value). An identity typed by a value type of one member is written as its compact text, so it reads as that member: it takes, or gives, a value of the member's type (a `CustomerNumber` identity of one `code : string` member and a `string` field). A pin whose own identity takes another pin's value (`code = summer.code`, a shelf coded after the sale it holds) has that identity before any row is drawn, so the other pin states the value: its `id` when the value taken is its identity; otherwise a text, a number, a boolean, a date or an enum member it writes for that slot, on its own or inside a value it states (`banner = { text: "Summer" }` states `banner.text`), and not a value it takes in turn or `none`. An `id` the pin states as well is that same value (SYN-E027 otherwise).
- **Owned parts.** `in owner.collection` places the pin in the collection of another pin: a child entity in its aggregate (`in first.shipments`), an element of an owned collection of values (`in first.lines`). A collection of child entities that no reference names (`entities { BundleItem }` alone) is called as GENERATION-METAMODEL.md, Individual, says: the name the owner's expressions use for it (`every item in bundleItems { … }` gives `in deskSet.bundleItems`), else the child's name with a lower-case initial (`in deskSet.bundleItem`). The owned parts a scenario does not pin are drawn around the pinned ones, by the child's `per` population.
- **Placed by a link.** A pin of a row source generated `per` a parent that holds no collection of it (a `Review per Product`, the review referencing its product, the product holding no reviews) names its parent by its own reference back to it (`product -> lamp`) instead of `in`. Without that link it is refused (SYN-E028); a link to a pin of another class is refused as any link is (SYN-E027).
- **A pin of a copy's target.** A row of a copy's target is the copy of one source row, and its pin says which: `copy of <key>`, right after the class, names a pin of the copy's source class (SYN-E027 for a key that names no pin; SYN-E028 for a pin of another class, a class that is no copy's target, a pin of a target without `copy of`, or two pins copying the same row). For a re-entry, the fields the pin states replace what the copy would have written, its drift included; its other copied fields are copied without drift, so the pin says exactly where it disagrees, and `none` states an absent value. Its copy is typed at an instant drawn as the copy's delay, no later than `as-of` (SYN-E028 when the source pin is never selected early enough). For a projection, which follows its source, the pin gives the row a label, a description and notes only: values, links or a history are refused (SYN-E028); and the row exists only if the last run before `as-of` selects its source (the `where` holds on the source pin then), which the generator checks against the source's history (SYN-E028). A copy pin takes no `in` and no `history` (its first step is the copy's), and an `id` only when the copy does not map the target's identity (SYN-E028).

  ```
  tag    = PriceTag copy of lamp label "The tag that reads 49.00" { amount = 49.00 }
  listed = ListedProduct copy of lamp label "The lamp on the site"
  ```
- **History.** `history { state at instant … }` lists the states the instance went through, the first one reached from `[*]`, each at its instant. A `state` is a state of the class's first machine; a class with several machines writes `Machine.state`. synthy walks the first machine; a state of another machine is refused (SYN-E027) until it walks several. Two consecutive states must be joined by a transition of the instance's machine; when several are (a self-loop `pending → pending` on two operations, two transitions between the same states), `on "operation"` names the one taken. Each state becomes an accepted command step at its instant, running the operation of that transition, and the reactions that step triggers run as for any row. The last state is the instance's state. Two states may share an instant; none comes before the one before it. A history may begin before the horizon, since a story's instance has a past (a customer since long before the month the scenario covers): its steps come first in the log, at their own instants. No instant lies after `as-of`, where nothing of it has happened yet (SYN-E027). A pin of a class with a machine and no history takes a state given as a value of the state field (the enum field covering the machine's states, as SYN-W006 says; `status = delivered`) as its final state, with a walk the generator draws to it; with neither, the generator walks it as any row of its population. On a pin with a history, a value of the state field is its last state (SYN-E027 otherwise).
- **Notes.** `note [path] "label" ["detail"] [broken]` states the author's verdict on the instance (on the slot `path`, or on the instance as a whole), which no tool evaluates: it holds unless it says `broken`. The generation writes it as a check with that verdict (`holds: true`, or `holds: false` for `broken`), whose source is a `note` named by the pin's key, with its `path` and `detail` when given.
- **Description.** `:: "…"` after the label is a sentence about the instance for a reader; the generation writes it as `$description`.

How a value is displayed (a currency, a duration, a compact address) is the reader's business, not the scenario's: a pin says what exists, not how it reads.

### A pin among the populations

- A pin is one row of its row source. `Customer count 200` with one pinned customer gives 199 drawn customers and the pin. A count smaller than the number of pins of its row source is refused (SYN-E028). A row source that has pins and no population has exactly its pins, and they are its rows wherever the scenario needs some: a `per` child is drawn under them, a word list or a distribution shapes their drawn slots (SYN-E003 only for a row source with neither population, given nor pin).
- A pin `in` an owner counts toward the owner's `per` range: `OrderLine per Order 1..5` with one pinned line in `first` draws `first` 0 to 4 more lines. More pins in one owner than the range allows is refused (SYN-E028). A pin of a `per` row source without `in` is refused (SYN-E028).
- A row source may have a given and pins: the pins are rows in addition to the given's, and a pin's identity may not be one the given supplies (SYN-E027).

### What is fixed and what is drawn

- **Fixed:** the identity when given, the label, the values, the links, the history, the notes. The generator never changes them: not to meet an outcome, not to repair an invariant.
- **Not stated:** what the pin's history or walk sets (its state field, a field an operation of a step sets) is set by them. Any other slot the pin does not state takes the default the model declares for it, when there is one; else, when the model requires it, it is drawn (by the outcomes that set its column, its type and constraints, the vocabulary and the distributions); else, an optional slot without a default, it is left empty (`null-rate` does not apply to a pin). The same holds for the members of a value the pin states in part: `price = { amount: 120 }` takes its `currency` from the default the model declares. The links the pin does not state, the owned parts it does not pin and the walk when no history is given are drawn. The repair of an invariant may change a drawn slot of a pinned row to make the invariant hold; it never changes a pinned one.
- **Outcomes.** A pin is a fixed point of every outcome on its row source. A mix counts the pinned final states and walks the other rows to the rest; a share counts the pinned values; a total, a curve or a rollup splits what the pinned amounts leave over the drawn rows. A figure the pins make unreachable is refused, naming the pin (SYN-E028).

### Contradictions

| Code | Refuses or reports |
|---|---|
| `SYN-E027` | a pin that does not fit the model: a key used twice or `none`, an unknown class, slot or member, a value of the wrong kind, not an enum member, a value fixed through a reference or on a reference, an identity of the wrong type or taken twice, an identity taken from a value the other pin does not state or that differs from the pin's `id`, an `id` on a pin of a value type, a link to an unknown key or to a class the reference does not accept, a `copy of` that names no pin, a state of a machine other than the first, a value of the state field other than the history's last state, `in` a collection that does not hold the class, a history whose consecutive states no transition joins, an `on` that names no such transition, instants out of order or after `as-of` |
| `SYN-E028` | a pin that contradicts a population, a copy or an outcome: a count below the pins, more pins in an owner than its `per` range, a pin of a `per` row source without `in` (or, when its parent holds no collection of it, without its link back to the parent), a pin of a copy's target without `copy of` or with one that names a pin of another class, a `copy of` on a class that is no copy's target, two pins copying one row, values, links or a history on a projection's pin, `in` or a history on a copy pin, an `id` on one whose copy maps the identity, a share, mix, total, curve or rollup the pinned values make unreachable |
| `SYN-W018` | a pin that breaks a rule of the model: a constraint, an invariant, a precondition of a step of its history. The pin is kept as stated and the generation's check of that rule shows it broken: a story may be about a broken rule |
| `SYN-W020` | a pin's note and a rule on the same slot: a note of a pin states the author's verdict on a slot a rule of the model also checks. The generation keeps both, the note as the author wrote it, the rule as evaluated; they may disagree. Only a rule on the slot's value counts (a bound, a pattern, an invariant), not its presence or its type. Reported in the generation's `warnings`, since only the evaluation knows which rules read that slot |

In a scenario with pins, the model's rules are evaluated on the pinned instances and on what they own, by default: the generation writes a check for each rule that applies to them (an invariant, a field constraint, a precondition of a step of their history, an agreement between pinned instances), holding or not, with the rule's `enforcement` when it has one. The other rows follow the checks the generator is asked for. Where a pin's note and an evaluated rule check the same slot of the same instance, both are kept and the generator warns (SYN-W020).

Relations:
- 1..1 "is an instance of" relation with a row source of the domain model
- 0..n "links to" relation with other pins, through references of its class
- 0..1 "is owned by" relation with another pin, through one of its collections
- 0..n "went through" relation with states of its class's machine

## Copy

A **copy** says that the rows of one entity mirror the rows of another, field by field, as two systems do when one holds a copy of what the other owns. It comes in two uses, plainly different:

- a **projection** follows its source: a read-only entity that a projection adapter brings up to date from the context it is sourced from, at each run of a schedule (`refreshed …`);
- a **re-entry** is copied once: a row of an entity someone types again from what they read elsewhere, created when its source row appears (`after …`), and then living its own life in its own context.

```
copies {
    ListedProduct from Product where available = true refreshed daily at 02:00 {
        sku   = id
        title = name
        price = price.amount
    }
    PriceTag from Product after 1h .. 3d {
        label        = name retyped
        amount       = price.amount mistyped 2%
        catalogueRef = omitted
    }
}
```

- **Target and source.** `Target from Source` names the entity whose rows are copies and the entity they copy. The source is an entity or aggregate of another bounded context. For a projection, the target is a read-only entity and the source an entity of the context the target is `sourced-from` (SYN-E029 otherwise). When the model's read-only entity names its source entity (`sourced-from Catalogue.Product`), `from` may be left out; written, it names that entity (SYN-E029 otherwise).
- **Which rows.** `where condition` restricts the source rows that have a copy: a condition on the source row's own fields and state, written as a rate's predicate is, its paths without the source's name (`available = true`, `status = paid and not archived`). Without it, every source row has one.
- **The fields.** Each `field = path` copies, into the target's field, the value the path reads on the source row, without the source's name (a field, a member of a value, a field through one reference of the source). `field = omitted` leaves the target's field empty; `omitted` is read first, so a source field of that name cannot be copied. The target's fields the copy does not list are drawn as for any row. A path that does not resolve, or whose type the target's field cannot hold, is refused (SYN-E029). The field list is what the scenario gives when the model does not. A read-only entity that names its source entity and maps its slots in the model (`sourced-from Catalogue.Product { title = name }`, a slot it leaves out taking the source's field of its name) gives the copy its fields: the copy is then left with its schedule, when the model gives none, and its drift. A field the model maps is written with its drift alone (`title retyped 10%`), or with the model's own path; another path is refused (SYN-E029), and so is a field written with its drift alone that the model does not map. Such a copy may have no field list at all (`ListedProduct refreshed daily at 02:00`).
- **The rows it makes.** One target row per source row the `where` selects. The target's population is the copy's: a population on the target as well is refused (SYN-E029). The target's identity is copied when the list maps it, drawn otherwise; two copies that would share an identity are refused (SYN-E029). A target that is itself the source of a copy is copied after it; copies that copy each other in a cycle are refused (SYN-E029).

### Projection

`refreshed daily at hh:mm`, `refreshed every <duration>` (from the horizon's start) or `refreshed every <duration> at hh:mm` gives the schedule of the runs. A read-only entity whose model declares when it is refreshed (`synced-via asynchronous-projection every "0 2 * * *"`, or `on change`) has its schedule there, and the copy gives none (SYN-E029). A projection is only for a read-only entity whose `synced-via` is `asynchronous-projection` (SYN-E029 for a writable entity: a row someone writes again is a re-entry; for a read-only entity `synced-via synchronous-query` see below).

- **It lags.** At each run, the projection becomes what its source is at that instant: a target row is created for each source row the `where` now selects, changed where a copied field differs, removed for a source row the `where` no longer selects. Between two runs it shows its source as of the last run. A source row that appears after the last run before the snapshot (`as-of`) has no copy in the generated data.
- **In the log,** each run that changes something is one step of kind `refresh` at the run's instant: its `projection` names the read-only entity and the entity it copies, its `operation` the `projected-by` service, its `created`, `removed` and `changes` what the run did to the projection's rows. It has no `about`: it is about the whole projection. It is exact. Until the step that creates it, an instance of a projection does not exist in its context.
- **Without a schedule,** in the copy or in the model, a projection is copied at each change of its source, with no lag, and the generator says so (SYN-W019). A model that says `on change` says it on purpose: no warning.

A read-only entity `synced-via synchronous-query` keeps no copy: each read asks the source. It is not generated as rows. A reference to it points at an instance of the source entity, the projected one (a generation's reference to a read-only entity accepts an instance of its source context); a copy of it gives the source entity (`CatalogueEntry from Product`) and its field list, and takes no schedule (SYN-E029).

### Re-entry

`after d1 .. d2` gives the delay between the moment a source row is selected (it is created, or the `where` starts to hold on it) and the moment its copy is typed in, drawn in `[d1, d2]`; `after d` alone is a fixed delay `d`. A re-entry is for an entity that is not read-only (SYN-E029 for a read-only entity, whose rows nobody types).

- **Copied once.** The copy takes its values from the source row as it stands at the copy's instant, then lives in its own context: a later change of the source does not reach it. A copy whose instant falls after `as-of` does not exist yet.
- **In the log,** the copy is created by the step that creates a row of its entity in its own context: the start transition of its machine when it has one, with that operation, at the copy's instant; for an entity without a machine, a step of kind `command` naming the creating operation the model declares, or no step, the row existing from step 0 like any row without a machine. That step is `causedBy` the source's step that made the `where` hold (its creation, or the transition into the selected state), with the event that step emitted when it emitted one.

### Drift

A copied field may be written with the deliberate differences a hand copy shows, so that the disagreements an agreement of the model is about appear in the data and its check shows them by itself:

- `retyped [p%]`: written again by hand: the same value with a small difference (case, accents, spacing, an abbreviation, word order), on every copied row, or on `p%` of them. A number retyped is rounded one place coarser (903.75 → 903.8, 903.7 → 904, 128 → 130); a number already round at that place (120, 7) reads the same;
- `mistyped p%`: on `p%` of the rows, one character or one digit changed;
- `omitted [p%]`: not copied: the target's field is left empty (null), on every copied row or on `p%` of them.

Drift is drawn from its own stream: the same seed gives the same differences on the same rows. A rate lies in (0, 100%]. `retyped` and `mistyped` vary a text (`string`) or a number; on a uuid, a date, an instant, a boolean or an enum they are refused (SYN-E029): a uuid with one character changed is no uuid.

### Same values

Each copied field without drift, and each pin value taken from another pin, holds the same value in two places: the generation records the pair as a same value (`from` the copy, `to` its source). A field with drift records it only on the rows where the two values are still the same. For a projection, which lags, the pair is recorded on the rows where the two values are equal at the snapshot. A copy's description (`:: "…"`) labels the same values it writes, and a description on a value taken from another pin labels that pair: the generation writes it as the same value's `label`.

### Codes

| Code | Refuses or reports |
|---|---|
| `SYN-E029` | a copy that does not resolve or does not hold: an unknown target or source, a source that is not an entity or aggregate of another context, a path that does not resolve or whose type the target cannot hold, a path through more than one reference, a source outside the target's `sourced-from` context, a projection on a writable entity or a re-entry on a read-only one, a schedule and a delay together, a schedule on a read-only entity read by synchronous query, a population on the target, a field copied twice, two copies that would share an identity, copies that copy each other in a cycle, a drift on a field it cannot vary or a rate out of range; against the model's read-only entity, a `from` other than the source entity it names, or none when it names none, a path other than the one it maps, a field written with its drift alone that it does not map, a schedule when it declares its refresh |
| `SYN-W019` | an asynchronous projection without a schedule: copied at each change of its source, with no lag |

Relations:
- 1..1 "copies into" relation with an entity or read-only entity of the domain model (the target)
- 1..1 "copies from" relation with an entity of another bounded context (the source)
- 0..n "maps" relation with fields of the target, each from a path on the source

## Vocabulary

Where text columns take their words: names, emails, addresses, phones, product and company names, descriptions. A **pack** holds them for one locale: first and last names, places (a city with its postal-code shape and region), streets and how an address is written, phone shapes, company and product words, filler words. synthy ships built-in packs as data files; a scenario names one, or a pack file of its own that may extend a built-in one. A **word list** gives one text field its values.

```
vocabulary {
    locale fr                                   // intl (the default), en, fr, de, es, it, nl, "en-GB", …
    pack "vocab/fr-ch.json"                     // a pack file, next to the scenario
    Product.name words "vocab/wines.txt"        // one value per line, or a JSON list of strings
    Customer.segment words [ "retail", "pro" ]
    Book.title grammar "vocab/titles.json" by Book.genre   // a generative grammar (below)
    AccountNumber as iban                       // a kind of typed value (see Typed values)
}
```

- **One person, one place.** A row's name, email, address and phone come from one person living in one place of the pack, so they agree. The default pack, `intl`, mixes the European ones: each row draws a locale, and product words come from one language.
- **Text only.** Swapping packs changes text columns only: every number, date, enum, boolean and identity stays byte-identical, because each text value draws from a stream of its own.
- **Word lists** apply to text fields of a generated or given row source, and to lists and sets of text, whose elements they draw (SYN-E024 otherwise). Their values must fit the field's length and pattern, and a unique field needs at least as many distinct words as rows (SYN-E024). Word lists hold values for one field each: never rows, never numbers or identifiers.
- **Grammars** compose a text field instead of listing it, in the Tracery style: a JSON file next to the scenario, each key a symbol, each value a list of texts in which `#symbol#` names another symbol and `#symbol.capitalize#` applies a modifier (`capitalize`, `capitalizeAll`, `lower`, `upper`, `a`, `s`). synthy expands `origin`; with `by`, the row's value of that field (an enum, boolean or text field of the same entity or of its per parent) names the start symbol (`fantasy`, `scifi`, `true`), `origin` when the grammar has none of that name. A grammar may name the row's own person and place, `#first#`, `#last#`, `#city#`, `#region#`, `#country#`, and the pack's words, `#word#`, `#noun#`, `#line#`, `#company#`, `#number#`; its own symbol of the same name wins. Each expansion draws from the value's forked stream, so a grammar changes its column only. A field has a word list or a grammar, not both; a grammar on a field that is not text, a file that is not a grammar (a symbol without texts, a `#symbol#` the grammar does not define, an unknown modifier), or one that cannot start (no `origin`, no symbol for a value of `by`) is SYN-E024. A language model may write the grammar once, as data; it never writes a row.

```json
{ "origin": ["The #adj.capitalize# #noun#", "#noun.capitalize# of #city#"],
  "fantasy": ["The #adj# #noun# of the #realm#"],
  "adj": ["silent", "last", "iron"], "noun": ["crown", "harbour", "oath"], "realm": ["north", "deep"] }
```
- **Packs.** An unknown locale or a malformed pack file is SYN-E024. A pack file is a JSON object with `locale`, and optionally `extends` (a built-in pack), `country`, `currency`, `people { firstNames, lastNames }`, `places [ { city, postalCode, region } ]` (largest first), `streets { format, names }`, `phones`, `companies { format, names, suffixes }`, `products { format, nouns, lines }`, `words`. In a shape, `#` is a digit and `?` an uppercase letter.

Relations:
- 0..1 "draws from" relation with a vocabulary pack
- 0..n "lists the words of" relation with text fields of the domain model
- 0..n "composes with a grammar" relation with text fields of the domain model, each reading at most one field of the same entity or its per parent
- 0..n "binds a kind to" relation with value types and fields of the domain model (see Typed values)

## Typed values

A value type of the domain names a concept: `EmailAddress`, `Iban`, `Siret`, `Percentage`. synthy generates valid instances of that concept, not strings that look like one, and the certificate asks what the model declares about them. A **kind** is such a concept with a generator and a test of validity:

| Kind | Generates | The certificate also asks |
|---|---|---|
| `email` | the row's person at an example domain: `camille.martin214@example.org` | |
| `phone` | a number in the pack's reserved fiction ranges, in the row's country | |
| `url` | an https URL at `www.example.com` | |
| `slug` | lowercase words joined by hyphens | |
| `postcode` | the postal code of the row's place | |
| `iban` | an IBAN of the row's country, its national and mod-97 check digits right | mod-97 and the country's length |
| `bic` | a BIC of a bank in the row's country | |
| `siren` | a French company number, the row's company | Luhn |
| `siret` | the row's SIREN, an establishment number, Luhn over the 14 digits | Luhn |
| `vat` | a VAT number of the row's country (FR, DE, IT, ES, NL, BE, GB) | the country's check |
| `isbn` | an ISBN-13 in the registration group of the row's language | GS1 check digit |
| `ean` | an EAN-13 with the GS1 prefix of the row's country | GS1 check digit |
| `card` | a payment card number in a processor test range | Luhn |
| `color` | a hex color, `#rrggbb` | |
| `ip` | an IPv4 address in the documentation blocks (RFC 5737) | |
| `plate` | a licence plate shaped like the row's country's | |
| `percentage` | a number in `[0, 100]`, within the field's own bounds | |
| `money` | an amount of the scenario's decimals, never negative, and the pack's currency | |
| `text` | no kind: the field's pattern or its name decides | |

A field gets its kind by precedence:

1. **A binding** in the vocabulary: `Iban as iban` (a value type with one text field), `Iban.value as iban` (one field of a value type, wherever it is used), `BankAccount.iban as iban` or `Customer.contact as phone` (a field reached from an entity, at that place only). `percentage` binds a numeric field; `money` a value type with one numeric field and at most one text field, or a numeric field.
2. **A name**: of the value type that holds the field (`EmailAddress.value`, `PhoneNumber.number`), of the field itself (`Customer.email`, `Company.siret`), or of the field that holds its value type (`BankAccount.iban : AccountNumber`). A name calls for a kind only when the kind's values can satisfy the field's pattern and lengths.
3. **The pattern**: without a kind, a text field with a `pattern(...)` is generated from the pattern.
4. Otherwise, the field's name chooses words from the pack: a person, a place, a company, a sentence, a code.

- **The pattern constrains every kind.** A kind's value that does not match the field's pattern or lengths is drawn again, then the pattern's own generator takes over. A kind reads a country the pattern fixes: `pattern("^FR\\d{2}[A-Z0-9]{23}$")` gives French IBANs whatever the pack. Otherwise it writes the row's country, and Germany for a country it has no format for.
- **One row, one company.** The SIREN, the SIRET and the French VAT number of a row agree, and an IBAN and a BIC carry the row's country.
- **Safe values.** Phones lie in the ranges regulators keep for fiction, addresses at example domains, IPs in the documentation blocks, card numbers in processor test ranges.
- **Text only.** A typed value draws from a stream of its own, like every text value: swapping packs still changes text columns only.
- **Bindings are checked** (SYN-E024): an unknown kind, a target that is an entity alone, a field of another sort than the kind's, a value type with several candidate fields, a path through a reference, or a kind none of whose values fits the field's lengths or pattern. A name whose kind the field's constraints rule out is a warning (SYN-W017), and `text` says on purpose that a field is not what its name suggests.
- **Givens meet the same definition.** A given cell of a typed column must be a valid instance of the kind: an IBAN failing mod-97 in a file is SYN-E023.
- **Patterns** are read in the subset synthy generates from and DuckDB reads as JavaScript does: literals and escapes, classes (`[a-z0-9_]`, `[^@]`), `.`, `\d \w \s` and their negations, quantifiers (`* + ? {n} {n,} {n,m}`), groups (`( )`, `(?: )`, `(?<name> )`), alternation and the anchors `^ $`. Lookahead, lookbehind, backreferences, `\b`, `\p{…}` and POSIX classes are a warning (SYN-W016): values come from the field's kind or name and may not match, and no question asks about the pattern.
- **The domain stays free of generation concerns.** No annotation is added to the domain language; the value type's name and constraints are the domain's own words, and the binding lives in the scenario.

Relations:
- 0..1 "realised by" relation between a value type or a field of the domain model and a kind

## Distributions

How one field's values spread: an **advisory** shape, never a fact. An outcome always wins: on a column whose sum a curve, a total or a rollup fixes, the shape only decides how each sum is split; on a column a share, a rate or a mix sets, a shape never applies (SYN-W013).

```
distributions {
    Product.price.amount  lognormal median 25 sigma 0.9
    OrderLine.quantity    zipf 1.6              // whole numbers within the field's bounds
    OrderLine.product     zipf 1.1              // best sellers: a reference, or a key synthy infers
    Order.customer        zipf 0.8              // regulars: the oldest customers order most
    Customer.createdAt    uniform
    Product.price.amount when Product.rating = 5              lognormal median 120 sigma 0.4
    Order.totalAmount.currency when Order.shippingAddress.country = GB   among [ GBP ]
    Payment.method when Order.status = cancelled              among [ bankTransfer: 80%, paypal: 20% ]
    Order.shippingAddress from Order.customer.shippingAddress            // the customer's address, copied
    Order.totalAmount.currency when Order.customer.status = suspended  among [ EUR ]
}
```

| Shape | Fits | Means |
|---|---|---|
| `uniform` | numbers, dates, enums, word-listed text, references | every value equally likely |
| `lognormal median m sigma s` | numbers | a skewed amount: half below `m`; `s` from 0.25 (tight) to 1.5 (wide) |
| `zipf e` | bounded whole numbers, enums (declared order), word-listed text (list order), references | the first value is the most frequent, the k-th about k^-e as often |
| `among [ a, b ]` · `among [ a: 70%, b: 30% ]` | enums, booleans, numbers, text | one of the listed values, equally likely or by weight (weights sum to 1) |
| `from P` | a field of the type P has; P a path through one declared reference | the referenced row's value, copied (a value type whole) |

**Conditional rules.** A rule with `when` holds on the rows where one field equals a value; the rule without `when` (the field's default) on the others. Together, a field's rules are its conditional distribution: the value of one attribute decides how the next is drawn, one conditioning field per rule, like the adjacency rules of a tile-based procedural generator, but over the attributes of a row. The condition reads one enum, boolean, whole-number or text field of the rule's own entity, or of its `per` parent (`Payment.method when Order.status = cancelled`): a field that row stores itself or that one declared reference of it reaches, never a reference itself, a path through an inferred key or through two references, or a column an invariant computes, and never a field inside the very value the rule decides (the fields of one value are drawn together). The generator draws a row's fields in an order it fixes from the scenario alone, the conditioning field before the one it decides, so every column stays anchored; rules that read each other in a cycle are SYN-E026. The model still wins: a walked precondition that pins the field, or an invariant the repair pass makes hold, takes precedence on its rows, and the certificate says on how many.

**Through a reference.** A row's realism reaches the rows it references. A copy, `Order.shippingAddress from Order.customer.shippingAddress`, gives the field the value the referenced row holds: the source is a path from the same entity through exactly one declared reference (`references { customer : Customer }`, or a field typed by an entity), then fields of the target, nested value types allowed; its type is the field's own, the same primitive, the same value type copied whole (every column), the same enum. A condition and a grammar's `by` read through one declared reference likewise (`Order.totalAmount.currency when Order.customer.status = suspended among [ EUR ]`). Not through a key synthy infers (a `productId : uuid` field with no reference: a declared reference is read), not through two references, never a collection, never the identity, never a reference itself (a reference takes `uniform` or `zipf`). The referenced row's value is read after the reference is chosen: the generator draws such a field late, after the reference pass, still in its static order and from its own stream; where an optional reference has no target, the field keeps the value it was generated with. A copy may carry `when` like any rule. On a column an outcome sets or sums, a copy never applies (SYN-W013); a copy adds no edge to the cycle check.

A shape that does not fit its field, a parameter out of range (sigma and exponents in (0, 5]), a median outside the field's bounds, text without a word list, an `among` whose values the field cannot hold (a non-member, a number out of bounds, a text against the pattern, weights that do not sum to 1), a `from` whose source stays on the row, crosses two references or an inferred key, is a collection, or differs in type from the field (or a `from` on the identity or a reference), a condition that reads what it cannot, or two rules for one field and condition is SYN-E025. The certificate's plausibility section compares each rule with the data where it applies: a conditional rule over the rows its condition selects, the default over the rest; a copy asks that the column equals the referenced row's, through the join.

Relations:
- 0..n "shapes" relation with fields and references of the domain model
- 0..1 "reads" relation per rule with one field of the same entity or of its per parent, directly or through one declared reference
- 0..1 "copies" relation per `from` rule with one field reached through one declared reference of the same entity

## Options

Knobs of the generator — never facts about the data, so the certificate does not mention them.

```
options {
    alpha 2
    decimals 2
    null-rate 20%
    default-dwell 1d
    dwell {
        draft     --> confirmed : 4h
        confirmed --> shipped   : 2d
        shipped   --> delivered : 3d
    }
    reaction-latency 30s
    rejections 3
    recurring-events with-effects
}
```

- **alpha** — default Dirichlet concentration for exact splits (curves, totals, rollups). Positive; default 2.
- **decimals** — money-like measures are split in units of `10^-decimals`. An integer from 0 to 9; default 2.
- **null-rate** — the probability that an optional field nothing else decides is left null. In `[0, 1]`; default 0.2.
- **dwell** — the mean time a row spends in a state before a given transition fires, written with the machine's own arrow. Durations are `4h`, `2d`, `45min`, `30s`, `1w`, or a quoted ISO duration such as `"PT2H"` (SYN-E015). A dwell naming a transition no machine declares is a warning: it will never apply.
- **default-dwell** — the dwell of transitions `dwell` does not name. Default `1d`.
- **reaction-latency** — the longest delay between an event and the command a reaction issues in response: the window in which a forced transition follows its trigger, and the bound the certificate checks. A duration of at least one second (SYN-E015); default `1min`.
- **rejections** — how many rejected commands to generate per precondition (see [The domain's behaviour in the data](#the-domains-behaviour-in-the-data)). A non-negative integer (SYN-E015); default 3, `0` for none.
- **recurring-events** — which occurrences of a recurring temporal event the generation keeps: `all` (the default), or `with-effects`, only those that cause a step the document holds (a command a reaction issues, a transition), so that a story is not crowded with occurrences that change nothing.

## The domain's behaviour in the data

A scenario declares figures; the behaviour comes from the `.domain`, and the generator follows it. Every row with a state machine reaches its state through declared transitions from `[*]`, and every step of that walk honours the model.

- **Preconditions.** A transition fires only when its preconditions hold at that instant.
  - A condition on the row's own state, or on fields its walk sets, removes the paths that would break it.
  - A condition on fields generated after the walk is met by the values the rows that take the transition receive.
  - A condition on the row it is generated `per` places the child's steps where the parent's history allows them: a payment is captured while its order is a draft.
  - A condition on the rows generated `per` this one has every one of them in the required state when the step fires: an order is confirmed only once its payment is captured.
  - A condition on a row behind a plain reference restricts which row is referenced: an order is placed by an active customer.
  - A declared state no walk can reach once preconditions are read is a conflict (SYN-E017). So is a child mix its parents' histories cannot carry (`refunded 15%` of payments when only `10%` of orders end cancelled).
- **Reactions.** When a walked transition emits an event, every reaction listening to it issues its command within the reaction latency.
  - When that command drives a transition the reached row can take (the same row, the row it belongs to, the rows generated per it), the row takes it then.
  - An operation outside the machine is logged with the events it emits, and those may trigger further reactions.
  - An error or external event that no walk emits is recorded as the cause of the transition its reaction drives. Its other reactions follow from it: a payment that fails records `PaymentFailed`, which also cancels the order.
- **Temporal events.**
  - **Relative or absolute.** An event at a fixed offset after an event, or at an instant a walk sets, is a deadline on the row. If the row still stands where the reaction's transition applies when the deadline passes, it takes that transition then; any other exit comes first. A ride whose rider has not boarded five minutes after the driver arrived is cancelled for no-show.
  - **Recurring.** A recurring event is logged on its schedule, with the commands its reactions issue.
- **Invariants.**
  - **Repaired.** Row invariants over the row's own fields and the rows it references are repaired after generation: fields nothing else pinned take values that make them true. A state's invariants apply to the rows that end in that state.
  - **Per child.** `every x in children { body }` holds on every child.
  - **Checked.** `exists`, aggregates over children, alert-level invariants and agreements are questions only: the data may break them, by design for an alert.
- **Rejected commands.** Each precondition synthy can read also gets commands that must be refused. Each one is sent to an existing row at an instant where the condition is false, and that row stands in a source state of the transition, so only the precondition stops it. A precondition that restates the row's state (`status = authorized` on a transition from `authorized`) is also sent from other states, where the state machine refuses it just as well; the table says which (`in_source_state`). Any other precondition that holds wherever its operation applies gets none. Each names the reason the domain declares and the error event it fails with. A condition on the command's arguments gets a payload that breaks it. They are written in a table of their own, as fixtures for the implementation's tests, never as part of the history.

What synthy cannot do it reports, never approximates silently:
- **SYN-W007:** a precondition the walk cannot decide.
- **SYN-W011:** a reaction or a temporal event it does not carry out, such as an offset computed from a field, or a target reached through neither a `per` nor a reference.
- **SYN-W012:** a rejection-level invariant it only checks, on an entity or on a value type held as a field.
- **SYN-W021:** a transition whose operation sets, for certain (a literal, an enum member, `now()`, `today()`), what the state it enters forbids by a rejection-level invariant: the model refuses the step, and the rows the walk takes through it break the invariant.
- **SYN-W001:** an invariant or an agreement it cannot read.

The engine's README tabulates, construct by construct, what is enforced, what the certificate checks and what is reported: the **invertible subset** of this metamodel's companion, the domain metamodel.

## Storage formats

A scenario is one document with three encodings. `.synth` is the text people edit: the editor resolves every name against the `.domain` as it is typed. **JSON** and **YAML** hold the same document for programs, tools and language models, which write a data format more reliably than a language. The document is described by a JSON Schema, [`src/schemas/synth-scenario.schema.json`](../schemas/synth-scenario.schema.json), as the text is by `synth.ebnf`. YAML is not a second language: it has no construct JSON lacks, outcomes stay a list told apart by `kind`, and dot-paths stay strings that `synthesis check` resolves.

`specy-synth parse -f json|yaml` writes the document from a `.synth` file. `synthesis convert` goes in any direction, and the Specy app imports and downloads all three.

```yaml
$schema: https://specy.ai/schemas/synth-scenario/1.json
name: OrdersH1_2025
domain: orders.domain
seed: 42
horizon:
  from: "2025-01-01"
  to: "2025-07-01"
populations:
  - entity: Customer
    count: 200
  - entity: Product
    count: 60
  - entity: Order
    count: 1200
  - entity: OrderLine
    per: Order
    min: 1
    max: 5
outcomes:
  - kind: mix
    machine: Order.OrderLifecycle
    values:
      delivered: 0.72
      cancelled: 0.28
  - kind: rollup
    total: Order.totalAmount.amount
    parts: OrderLine.total.amount
    satisfies:
      - REQ-FIN-002
options:
  dwell:
    draft->confirmed: 4h
```

### From clause to key

| `.synth` | JSON / YAML |
|---|---|
| `scenario OrdersH1_2025 :: "…"` | `name`, `description` |
| `domain-source "orders.domain"` | `domain` |
| `requirements-source "orders.sysreq"` | `requirementsSource` |
| `seed 42` · `horizon 2025-01-01 .. 2025-07-01` · `as-of …` | `seed` · `horizon: { from, to }` · `asOf` |
| `Order count 1200 clock placedAt` | `{ entity: Order, count: 1200, clock: placedAt }` |
| `Customer count 300 since 2023-01-01` | `{ entity: Customer, count: 300, since: "2023-01-01" }` |
| `OrderLine per Order 1..5` | `{ entity: OrderLine, per: Order, min: 1, max: 5 }` |
| `Payment per Order exactly 1` | `{ entity: Payment, per: Order, exactly: 1 }` |
| `curve revenue M by C per month alpha 3 { 2025-01: 9000 over 40 rows }` | `{ kind: curve, name: revenue, measure: M, by: C, period: month, alpha: 3, values: { 2025-01: 9000 }, counts: { 2025-01: 40 } }` |
| `total M = 1280000` | `{ kind: total, measure: M, value: 1280000 }` |
| `share Payment.method { creditCard: 60% … }` | `{ kind: share, dimension: Payment.method, values: { creditCard: 0.6 } }` |
| `share D given G { paid: { web: 60% … } … }` | `{ kind: share, dimension: D, given: G, values: { paid: { web: 0.6 } } }` |
| `mix Order.OrderLifecycle { delivered: 72% … }` | `{ kind: mix, machine: Order.OrderLifecycle, values: { delivered: 0.72 } }` |
| `rate Product.available = true : 90%` | `{ kind: rate, predicate: "Product.available = true", values: 0.9 }` |
| `rate P by C per month { 2025-01: 90% }` | `{ kind: rate, predicate: P, by: C, period: month, values: { 2025-01: 0.9 } }` |
| `rate A.x = y and not (A.z or A.w != v) : 20%` | `{ kind: rate, predicate: "A.x = y and not (A.z or A.w != v)", values: 0.2 }` |
| `rollup T from P` | `{ kind: rollup, total: T, parts: P }` |
| `:: "…"` and `satisfies [REQ-…]` on an outcome | `description`, `satisfies` |
| `Product csv "products.csv"` · `json "…"` · `rows [ { … } ]` | `{ entity: Product, csv: products.csv }` · `json` · `rows` |
| `Product csv "c.csv" { price.amount from "price_eur" }` | `{ entity: Product, csv: c.csv, columns: { "price.amount": price_eur } }` |
| `regular = Customer id "…" label "…" :: "…" { … }` · `lamps = OrderLine in first.lines` | `pins: [ { key: regular, entity: Customer, id, label, description, values, links, history, notes } ]` · `{ key: lamps, entity: OrderLine, in: first.lines }` (a pin's keys in order: key, entity, copyOf, id, in, label, description, values, links, history, notes) |
| `tag = PriceTag copy of lamp { amount = 49.00 }` | `{ key: tag, entity: PriceTag, copyOf: lamp, values: { amount: 49 } }` |
| `name = "Sample customer"` · `status = active` · `totalAmount = { amount: 47.80 }` · `birthDate = none` | `values: { name: Sample customer, status: active, totalAmount: { amount: 47.8 }, birthDate: null }` |
| `loyaltyCode = regular.loyaltyCode` · `… :: "the card the regular passed on"` | `values: { loyaltyCode: { $pin: regular.loyaltyCode } }` · `{ $pin: regular.loyaltyCode, description: the card the regular passed on }` |
| `customer -> regular` · `referrer -> none` · `tags -> [ a, b ]` | `links: { customer: regular, referrer: null, tags: [a, b] }` |
| `history { draft at 2025-06-02T10:00:00Z on "Place an order" }` · `OrderLifecycle.draft at …` | `history: [ { state: draft, at: "2025-06-02T10:00:00Z", on: Place an order } ]` · `state: OrderLifecycle.draft` |
| `note shippingAddress "label" "detail"` · `note "label"` · `note "label" broken` | `notes: [ { path: shippingAddress, label, detail } ]` · `{ label }` · `{ label, holds: false }` |
| `ListedProduct from Product where available = true refreshed daily at 02:00 :: "…" { title = name }` | `copies: [ { target: ListedProduct, source: Product, where: "available = true", refresh: { every: 1d, at: "02:00" }, description, fields: [ { field: title, from: name } ] } ]` |
| `refreshed every 6h at 01:30` · `after 1h .. 3d` · `after 2d` | `refresh: { every: 6h, at: "01:30" }` · `after: { min: 1h, max: 3d }` · `after: { min: 2d }` |
| `amount = price.amount mistyped 2%` · `label = name retyped` · `catalogueRef = omitted 30%` | `{ field: amount, from: price.amount, drift: { kind: mistyped, rate: 0.02 } }` · `drift: { kind: retyped }` · `{ field: catalogueRef, drift: { kind: omitted, rate: 0.3 } }` |
| `vocabulary { locale fr  pack "p.json" }` | `vocabulary: { locale: fr, pack: p.json }` |
| `Product.name words "w.txt"` · `words [ "a", "b" ]` | `vocabulary: { words: [ { field: Product.name, file: w.txt } ] }` · `values: [a, b]` |
| `Iban as iban` · `Customer.contact as phone :: "…"` | `vocabulary: { bindings: [ { target: Iban, kind: iban } ] }` · `description` |
| `P lognormal median 25 sigma 0.9` · `P zipf 1.6` · `P uniform` | `distributions: [ { field: P, shape: lognormal, median: 25, sigma: 0.9 } ]` · `{ shape: zipf, exponent: 1.6 }` |
| `P when C = v lognormal median 120` | `{ field: P, when: { field: C, value: v }, shape: lognormal, median: 120 }` (`v` a text, a number or a boolean) |
| `P among [ a, b ]` · `P among [ a: 70%, b: 30% ]` | `{ field: P, shape: among, values: [a, b] }` · `values: { a: 0.7, b: 0.3 }` |
| `P from Q` | `{ field: P, shape: from, source: Q }` (a rule's keys in order: field, when, shape, median, sigma, exponent, source, values, description) |
| `Book.title grammar "t.json" by Book.genre` | `vocabulary: { grammars: [ { field: Book.title, file: t.json, by: Book.genre } ] }` (`rules: { origin: [ … ] }` in place of `file`, which `.synth` prints as a file named after the field) |
| `alpha 2` · `decimals 2` · `null-rate 5%` · `default-dwell 1d` | `options: { alpha, decimals, nullRate: 0.05, defaultDwell: 1d }` |
| `dwell { draft --> confirmed : 4h }` | `options: { dwell: { "draft->confirmed": 4h } }` |
| `reaction-latency 30s` · `rejections 3` · `recurring-events with-effects` | `options: { reactionLatency: 30s, rejections: 3, recurringEvents: with-effects }` |

### Rules of the document

- **`$schema`** comes first and names the schema, `https://specy.ai/schemas/synth-scenario/1.json`. Its last number is the format version. synthy reads version 1 and warns about any other (SYN-W010). A relative path to a copy of the schema file counts as version 1.
- **`parser`** is provenance: `{ name, version }`, written by `specy-synth parse` only. Every other writer leaves it out.
- **Every key is known.** An unknown key is refused by name, with the closest known key: `unknown key "cout". Did you mean "count"?` (SYN-E022, and an error in a schema-aware editor).
- **Fractions** are a number in `[0, 1]` or a percentage string such as `"72%"`. Readers turn percentages into numbers.
- **Only what `.synth` can write.** Names are identifiers. `satisfies` ids are `REQ-…` identifiers. `per` takes `exactly`, or `min` and `max`. A dwell key joins two state names, `draft->confirmed`. Dates are ISO dates or date-times, and a date-time without an offset is UTC. This is what keeps conversion lossless.
- **Canonical writing.** Keys come in the order of the table above, with `kind` and `name` first in an outcome and `description` and `satisfies` last. Indentation is two spaces. Empty `outcomes`, `givens`, `pins`, `copies`, `vocabulary`, `distributions` and `options` are left out. The parser and synthy write the same bytes for the same scenario, apart from the `parser` header.

A JSON Schema cannot state that `horizon.from` precedes `horizon.to`, that `min` does not exceed `max`, or that `2025-02-30` is not a date. synthy refuses those when it reads the document. Whether names resolve and figures add up is `synthesis check`, in every encoding.

### YAML

YAML is read with the **YAML 1.2 core schema**, so `2025-01-01`, `yes` and `on` are strings, and `true:` as a key of a boolean share is the member `true`. A YAML file is refused when it could mean different things to different readers:

- a key repeated in one mapping;
- several documents in one file;
- a tag outside the core schema, such as `!!timestamp`, `!!binary` or a custom `!tag`;
- a YAML 1.1 merge key, `<<`.

Anchors and aliases are accepted and expanded. Comments are allowed and dropped. Writers put double quotes on every scalar a YAML 1.1 reader such as PyYAML would read as something else: dates, `yes`/`no`, `on`/`off`, `1:20`.

### Editors

The schema gives JSON and YAML files completion, hover text from the metamodel, and errors on unknown keys and wrong types, in any editor that reads JSON Schema. Name resolution against the `.domain` stays with `.synth` in the editor and with `synthesis check` everywhere.

The schema is served at its `$id`, `https://specy.ai/schemas/synth-scenario/1.json` (CORS open, cached a day), as are the domain model's (`…/domain-model/1.json`) and synthy's output formats (`…/synthy-manifest/1.json`, `…/synthy-questions/1.json`, `…/synthy-certificate/1.json`).

- **JSON**: the `$schema` key is enough; VS Code and the other JSON language servers fetch it. Offline, a `json.schemas` setting mapping `*.synth.json` to a local copy, or a file written against one (`synthesis convert --schema ../schema/synth-scenario.schema.json`).

- **YAML** (VS Code's YAML extension, or any editor running `yaml-language-server`): a first-line modeline, pointing at the served schema or at a local copy, which works offline; or a `yaml.schemas` setting mapping the `$id` to `*.synth.yaml`.

  ```yaml
  # yaml-language-server: $schema=https://specy.ai/schemas/synth-scenario/1.json
  ```

synthy ships a copy of the schema as `specy-synthy/schema`.

### What conversion does not keep

Conversion keeps the document, not the text around it:

- comments and layout of a `.synth` or YAML file;
- the spelling of a fraction: `72%` and `0.72` are the same number, and `.synth` prints a percentage only when it is exact;
- a double quote inside a string, which a `.synth` string cannot hold (the printer writes `'` instead);
- YAML anchors, which are expanded.

## Conflicts

The generator refuses only on arithmetic impossibility and dangling references, never on "unusual". Everything it cannot enforce it reports as a warning, so the author knows exactly which declarations the certificate will and will not cover. Each refusal is a **conflict** in the style of a compiler error: a code, the declarations involved, the arithmetic when there is one, and a remedy.

| Code | Refuses when |
|---|---|
| `SYN-E001`, `SYN-E005` | a name does not resolve in the domain model |
| `SYN-E002` | a row source has two populations |
| `SYN-E003` | a `per` parent or a referenced row source has no rows; a range does not fit the declared cardinality |
| `SYN-E006` | a path crosses a reference, or its leaf has the wrong type for its role |
| `SYN-E007` | a share names a non-member or does not sum to 1 |
| `SYN-E008` | a mix names no machine, an unknown or unreachable state, or does not sum to 1 |
| `SYN-E009` | a rate predicate is unreadable, reads two row sources, or is out of `[0, 1]`; a share or a single-atom rate pins a state-driven column |
| `SYN-E010` | a period key does not match its period or the horizon; the timeline is inconsistent; a `since` after the horizon's end, or on a clock an outcome places in periods |
| `SYN-E011` | a figure cannot be reached within the declared bounds and counts; a total, or a curve or per-period rate by the row's own field, sits on a `per` population |
| `SYN-E012` | two outcomes set the same column (a rollup sets its parts); outcomes on one time axis disagree on the period; two mixes on one machine; a share is given a column nothing sets before it |
| `SYN-E013` | a rollup's child is not `per` its parent |
| `SYN-E014` | a row source has two givens, a given disagrees with its count, a given entity is `per` a parent, or an outcome sets a column a given supplies |
| `SYN-E015` | an option is out of range or a duration is unreadable |
| `SYN-E016` | row sources reference each other through mandatory references only: no generation order exists |
| `SYN-E017` | the domain's behaviour and the declared figures cannot meet: a mix names a state no walk reaches once preconditions and reactions are read, a child's mix asks for more than its parents' histories allow, an outcome pins a field of the same row that a walked precondition requires (a precondition reading another row only restricts which row is referenced) |
| `SYN-E020` | the in-browser build would produce more than 50 000 rows (the CLI has no such cap) |
| `SYN-E021` | the parsed domain model comes from a `specy-domain` older than 1.1.0, or from an unknown tool |
| `SYN-E022` | a JSON or YAML document is malformed: an unknown key, a wrong type, a form `.synth` cannot write, YAML outside the core schema |
| `SYN-E023` | a given does not fit the model: a cell of the wrong type, out of a bound, length or pattern, not a member, empty where required, repeated where unique, breaking an invariant, a state the machine lacks, a value that is not a valid instance of its column's kind; a mapped column or file column that does not exist; an enum given whose value type has no code field |
| `SYN-E024` | the vocabulary names an unknown locale or a malformed pack; a word list does not fit its field (not text, too long, against the pattern, too few words for a unique field); a grammar is given to a field that is not text or already has a word list, is not a grammar (a symbol without texts, an undefined `#symbol#`, an unknown modifier), or cannot start (no origin, no symbol for a value of `by`); a binding names an unknown kind, a target it cannot apply to, or a kind whose values cannot fit the field's lengths or pattern |
| `SYN-E025` | a distribution does not fit its field, has a parameter out of range or a median outside the bounds, shapes text that has no word list, lists `among` values the field cannot hold or weights that do not sum to 1, reads in its condition what a condition cannot (another entity than the row's own or its per parent, a reference itself, a path through an inferred key or through two references, a derived column, a date or decimal, a value the field cannot hold, a field inside the value it decides), copies with `from` what a copy cannot (a source on the row itself, through two references or an inferred key, a collection, a type other than the field's; the identity or a reference as the field), or repeats a field and condition |
| `SYN-E026` | the conditional rules and grammars of one entity read each other in a cycle, so no order draws each field after the ones it reads |
| `SYN-E027` | a pin does not fit the model (Pin, Contradictions) |
| `SYN-E028` | a pin contradicts a population or an outcome (Pin, Contradictions) |
| `SYN-E029` | a copy does not resolve or does not hold (Copy, Codes) |

Warnings (`SYN-Wxxx`) report what the generator decided for the author:

| Code | Reports |
|---|---|
| `SYN-W001` | an invariant or agreement it cannot read: neither enforced nor checked |
| `SYN-W002` | a state machine on an entity without a datetime field: a synthetic `_at` column carries the start instant |
| `SYN-W003` | a curve that may put some rows above an alert-level upper bound |
| `SYN-W004` | a defaulted horizon (the calendar year 2024) |
| `SYN-W005` | an optional reference to an entity that is not generated: the column stays null |
| `SYN-W006` | a machine without an enum field covering its states: a synthetic `_state` column carries the final state |
| `SYN-W007` | a transition precondition the walk cannot decide |
| `SYN-W008` | a cycle broken through an optional reference, filled once both tables exist |
| `SYN-W009` | a scenario without any population |
| `SYN-W010` | a `$schema` naming a format version it does not read |
| `SYN-W011` | a reaction or temporal event it does not carry out |
| `SYN-W012` | a rejection-level invariant it only checks, on an entity or on a value type held as a field |
| `SYN-W013` | a declaration that never applies: a distribution rule, a word list or a grammar on a column an outcome sets, a given supplies or an invariant computes; a median or an `among` on a summed column; `since` on an entity without a clock |
| `SYN-W014` | a column of a given file that matches no field: it is ignored |
| `SYN-W015` | an enum of a value type with no given instance for some members |
| `SYN-W016` | a pattern synthy cannot generate from (lookaround, backreference, `\b`, `\p{…}`): its values may not match, and no question asks about it |
| `SYN-W017` | a value type or field named like a kind whose values its pattern or lengths rule out: it follows the pattern or its name instead |
| `SYN-W018` | a pin that breaks a rule of the model, kept as stated |
| `SYN-W019` | an asynchronous projection without a schedule: copied at each change of its source |
| `SYN-W020` | a pin's note and a rule of the model check the same slot of the same instance: both are kept, and may disagree |
| `SYN-W021` | a walk breaks a state invariant: a transition's operation sets for certain what the state it enters forbids by a rejection-level invariant; the model refuses that step, and the rows taken through it break the invariant |

The Langium language server raises the same codes at edit time, including for a name that does not resolve: `SYN-E001` for an entity, `SYN-E005` for a path segment, `SYN-E007`, `SYN-E008` and `SYN-E009` for a member, a machine or a state, `SYN-E023` for a given's column, `SYN-E027` for a pin's names and `SYN-E029` for a copy's. A `.synth` that is clean in the editor is one the generator accepts. `synthesis explain <code>`, and the `explain_conflict` tool of synthy's MCP server, give each code's rule, its usual causes, what to change and a before/after written against the orders example.

## Requirement Traceability

An outcome states a business figure; when that figure comes from a requirement — "the system shall support 1 200 orders a month", "cancellations shall not exceed 10 %" — the outcome names it in its `satisfies` list, and the scenario declares the requirement file with `requirements-source`. The generator copies the identifiers onto the facts it writes, and the certificate's questions carry them: a passing question is evidence that data satisfying the requirement exists under the model.

```
scenario OrdersH1_2025 {
    domain-source "orders.domain"
    requirements-source "orders.sysreq"
    …
    outcomes {
        mix Order.OrderLifecycle satisfies [REQ-ORD-014] { … cancelled: 10% }
    }
}
```

A scenario traces to requirements only through its outcomes and its own `satisfies` list. It never traces to domain elements by identifier: it references them by name, and the reference is resolved, not declared.

The domain traces on its own side. A question that checks a precondition, a rejected command, an invariant, a reaction or a temporal event carries the `satisfies` of the element it checks (for a precondition, those of its operation and of the clause itself). The generator writes both into a **traceability map** next to the data. For each requirement, the map lists the declarations that cite it, the tables holding the evidence, the questions and what the certificate answered. When `requirements-source` is declared, the map also names each requirement, lists those no question covers, and lists the identifiers the requirements file does not declare.

## What the certificate proves

Every outcome becomes one or more **facts**, written from the declaration before or while rows are generated and never measured from the data: a row count, a sum per period, a category count, a foreign-key integrity, a cardinality range, a rollup equality, a bound, an allowed-value set, a temporal order.

The domain contributes its own facts:
- cardinalities of references, bounds of fields, enum members;
- the pattern, minimum and maximum length of every text column, and, for a column whose kind has a check digit (IBAN, SIREN, SIRET, VAT number, ISBN, EAN, card number), that every value has a valid one;
- the state column's allowed values and the consistency of a walk's timestamps;
- each enforced precondition, held at every transition it guards: the state a joined row was in at that instant is read from the transition log;
- each forced transition, which happened within the reaction latency of its trigger;
- each deadline, which fired on time whenever it was due;
- each command a reaction issued, linked to its trigger;
- each repaired or per-child invariant, which holds;
- each rejected command, which breaks its condition.

A verifier turns each fact into a SQL question with an expected answer and runs it on a database engine that shares no code with the generator. The certificate lists every question, its answer and its tier. **Hard** questions follow from declarations and must all pass. **Advisory** ones concern what the data may break by design: alert-level bounds and invariants, `exists`, aggregates over children, agreements. For an invariant, a comparison with a null value does not break it, as in a SQL CHECK; a precondition must positively hold. The questions and the tables are written next to each other, so anyone can re-run the verification without the generator.

Given rows add their own hard question: every supplied value of every row, unchanged.

### Plausibility

Conformance is not the whole picture: data can satisfy every declaration and still read oddly. A third section of the certificate, **plausibility**, reports what a reader would notice, each check with an expected value and a tolerance. It never gates the certificate.

- **Referenced rows exist first.** A row reached through a plain reference was created before the row that names it: a customer before the orders that name it. synthy picks among the rows that exist at the referencing row's start, moves a referenced row's free clock back, or the referencing row's free clock forward, when none does. An optional reference whose target points back (a loan's escalation) names a follow-up, created after. Rows whose clocks a walk or an outcome fixes cannot always be ordered; the check counts them.
- **No crowding before as-of.** A machine's transitions in the reaction latency before as-of, against what an even spread would put there. A walk that needs an effect still in flight at the snapshot is used only when the mix cannot be met without it.
- **Shapes, observed.** For each distribution rule: a lognormal field's median, or the spread of its 10th and 90th percentiles; the share of a Zipf field's most frequent value; that an `among` field holds only the listed values, and the share of the heaviest when weighted. A conditional rule is observed over the rows its condition selects (through the per parent when it reads one), the default rule over the rows no condition selects. Rows where the model set the field instead (a walked precondition pinned it, an invariant's repair changed it) are counted, and the question's tolerance allows them.
