# PostgreSQL Query Execution - Visual Diagrams

## Main Query Path Flow

```
┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
┃                         CLIENT                           ┃
┃                    (psql / JDBC / etc.)                  ┃
┗━━━━━━━━━━━━━━━━━━━━━━━━┯━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
                          │
                          │ "SELECT 1"
                          │
                          ▼
        ┌─────────────────────────────────────────┐
        │    PostgreSQL Backend Process (PID)     │
        └─────────────────┬───────────────────────┘
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 1: CONNECTION & QUERY RECEPTION      ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: exec_simple_query()                ║
    ║  File: src/backend/tcop/postgres.c            ║
    ║  Input: char* query_string                    ║
    ║  Action: Receive and start processing query   ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 2: PARSING                           ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: pg_parse_query()                   ║
    ║  File: src/backend/parser/parser.c            ║
    ║  Input: "SELECT 1"                            ║
    ║  Output: List<RawStmt>                        ║
    ║  Action: Lexical + Syntax Analysis            ║
    ║                                               ║
    ║  "SELECT 1" → Tokens → Parse Tree:            ║
    ║  ┌─────────────────────────────────┐          ║
    ║  │  RawStmt                        │          ║
    ║  │    └─ SelectStmt                │          ║
    ║  │         └─ targetList           │          ║
    ║  │              └─ A_Const (val=1) │          ║
    ║  └─────────────────────────────────┘          ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 3A: SEMANTIC ANALYSIS                ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: parse_analyze()                    ║
    ║  File: src/backend/parser/analyze.c           ║
    ║  Input: RawStmt                               ║
    ║  Output: Query                                ║
    ║  Action: Type checking, name resolution       ║
    ║                                               ║
    ║  Query Tree (semantically validated):         ║
    ║  ┌─────────────────────────────────┐          ║
    ║  │  Query                          │          ║
    ║  │    commandType: CMD_SELECT      │          ║
    ║  │    targetList                   │          ║
    ║  │      └─ TargetEntry             │          ║
    ║  │           └─ Const(INT4, val=1) │          ║
    ║  │    rtable: []                   │          ║
    ║  └─────────────────────────────────┘          ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 3B: QUERY REWRITE                    ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: QueryRewrite()                     ║
    ║  File: src/backend/rewrite/rewriteHandler.c   ║
    ║  Input: Query                                 ║
    ║  Output: List<Query>                          ║
    ║  Action: Apply views, rules, RLS              ║
    ║                                               ║
    ║  For "SELECT 1": No changes (no rules)        ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 4: PLANNING & OPTIMIZATION           ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: standard_planner()                 ║
    ║  File: src/backend/optimizer/plan/planner.c   ║
    ║  Input: Query                                 ║
    ║  Output: PlannedStmt                          ║
    ║  Action: Generate optimal execution plan      ║
    ║                                               ║
    ║  Execution Plan Tree:                         ║
    ║  ┌─────────────────────────────────┐          ║
    ║  │  PlannedStmt                    │          ║
    ║  │    commandType: CMD_SELECT      │          ║
    ║  │    planTree:                    │          ║
    ║  │      Result                     │          ║
    ║  │        startup_cost: 0.00       │          ║
    ║  │        total_cost: 0.01         │          ║
    ║  │        plan_rows: 1             │          ║
    ║  │        targetlist:              │          ║
    ║  │          └─ Const(val=1)        │          ║
    ║  └─────────────────────────────────┘          ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 5: PORTAL CREATION                   ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: PortalStart()                      ║
    ║  File: src/backend/tcop/pquery.c              ║
    ║  Action: Create execution context             ║
    ║                                               ║
    ║  Portal Structure:                            ║
    ║  ┌─────────────────────────────────┐          ║
    ║  │  Portal ""                      │          ║
    ║  │    sourceText: "SELECT 1"       │          ║
    ║  │    strategy: ONE_SELECT         │          ║
    ║  │    queryDesc: ───────────┐      │          ║
    ║  └────────────────────┬─────┘      │          ║
    ║                       │            │          ║
    ║                       ▼            │          ║
    ║  ┌─────────────────────────────────┐          ║
    ║  │  QueryDesc                      │          ║
    ║  │    plannedstmt: PlannedStmt     │          ║
    ║  │    estate: ExecutorState        │          ║
    ║  └─────────────────────────────────┘          ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 6: EXECUTION                         ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: ExecutorRun()                      ║
    ║  File: src/backend/executor/execMain.c        ║
    ║  Action: Execute plan, produce tuples         ║
    ║                                               ║
    ║  Execution Flow:                              ║
    ║  ExecutorRun()                                ║
    ║    └─ ExecutePlan()                           ║
    ║         └─ ExecProcNode()                     ║
    ║              └─ ExecResult()                  ║
    ║                   └─ Evaluate: Const(1)       ║
    ║                        └─ Create tuple        ║
    ║                                               ║
    ║  Result Tuple:                                ║
    ║  ┌─────────────────────────────────┐          ║
    ║  │  TupleTableSlot                 │          ║
    ║  │    tts_values[0] = Datum(1)     │          ║
    ║  │    tts_isnull[0] = false        │          ║
    ║  │    tts_nvalid = 1               │          ║
    ║  └─────────────────────────────────┘          ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 7: RESULT FORMATTING                 ║
    ╠═══════════════════════════════════════════════╣
    ║  Function: printtup()                         ║
    ║  File: src/backend/access/common/printtup.c   ║
    ║  Action: Format tuple for network protocol    ║
    ║                                               ║
    ║  Protocol Message (simplified):               ║
    ║  ┌─────────────────────────────────┐          ║
    ║  │  'D' (DataRow)                  │          ║
    ║  │  Length: 11                     │          ║
    ║  │  Fields: 1                      │          ║
    ║  │  Field[0] length: 1             │          ║
    ║  │  Field[0] data: "1"             │          ║
    ║  └─────────────────────────────────┘          ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
    ╔═══════════════════════════════════════════════╗
    ║    STAGE 8: CLEANUP                           ║
    ╠═══════════════════════════════════════════════╣
    ║  Functions:                                   ║
    ║    • ExecutorFinish()                         ║
    ║    • ExecutorEnd()                            ║
    ║    • PortalDrop()                             ║
    ║  Action: Free memory, close resources         ║
    ╚═══════════════════════════════════════════════╝
                          │
                          ▼
        ┌─────────────────────────────────────────┐
        │    Ready for next query!                │
        └─────────────────────────────────────────┘
```

## Data Structure Transformation Timeline

```
Time ────────────────────────────────────────────────────────────────▶

Stage 1:  "SELECT 1"
          │
          │ PARSING
          ▼
Stage 2:  RawStmt
          └── SelectStmt
              └── targetList: [A_Const(1)]
          │
          │ ANALYSIS
          ▼
Stage 3:  Query
          ├── commandType: SELECT
          ├── targetList: [TargetEntry → Const(INT4, 1)]
          └── rtable: []
          │
          │ REWRITE (no changes)
          ▼
Stage 3b: Query (same)
          │
          │ PLANNING
          ▼
Stage 4:  PlannedStmt
          └── planTree: Result
              ├── cost: 0.01
              ├── rows: 1
              └── targetlist: [Const(1)]
          │
          │ EXECUTION
          ▼
Stage 6:  TupleTableSlot
          ├── tts_values[0] = 1
          └── tts_isnull[0] = false
          │
          │ FORMATTING
          ▼
Stage 7:  Protocol Bytes: ['D', 11, 1, 1, '1']
          │
          │ TO CLIENT
          ▼
Result:   ?column?
          ─────────
                  1
```

## Memory Context Hierarchy

```
TopMemoryContext (persistent)
│
├── MessageContext (per-message)
│   │
│   └── PortalContext (per-portal)
│       │
│       ├── PortalHeapMemory
│       │
│       └── ExecutorState
│           │
│           ├── Per-query memory
│           │
│           └── Per-tuple context (reset after each tuple)
│
└── CacheMemoryContext
    └── (catalog cache, plan cache, etc.)
```

## Function Call Stack (for SELECT 1)

```
PostgresMain()                          [Main backend loop]
  │
  └─ exec_simple_query()                [Simple query protocol]
       │
       ├─ pg_parse_query()              [Parse SQL]
       │    └─ raw_parser()
       │         └─ base_yyparse()      [Bison parser]
       │
       ├─ pg_analyze_and_rewrite()
       │    ├─ parse_analyze()          [Semantic analysis]
       │    │    └─ transformStmt()
       │    │         └─ transformSelectStmt()
       │    │
       │    └─ pg_rewrite_query()       [Rule system]
       │         └─ QueryRewrite()
       │
       ├─ pg_plan_queries()             [Planning]
       │    └─ pg_plan_query()
       │         └─ planner()
       │              └─ standard_planner()
       │                   └─ subquery_planner()
       │                        └─ grouping_planner()
       │                             └─ create_plan()
       │
       ├─ CreatePortal()                [Create portal]
       ├─ PortalDefineQuery()
       │
       ├─ PortalStart()                 [Initialize executor]
       │    └─ CreateExecutorState()
       │
       ├─ PortalRun()                   [Execute]
       │    └─ ExecutorRun()
       │         └─ ExecutePlan()
       │              └─ ExecProcNode()
       │                   └─ ExecResult()  [For SELECT 1]
       │                        └─ ExecEvalExpr()
       │
       ├─ PortalDrop()                  [Cleanup]
       │    ├─ ExecutorFinish()
       │    └─ ExecutorEnd()
       │
       └─ return to client
```

## Plan Node Types (Examples)

```
┌──────────────────────────────────────────────────────────┐
│  Query: SELECT 1                                         │
│  ┌────────────┐                                          │
│  │   Result   │  ← No table access, just eval constant   │
│  └────────────┘                                          │
└──────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────┐
│  Query: SELECT * FROM table                              │
│  ┌────────────┐                                          │
│  │  SeqScan   │  ← Sequential scan of table              │
│  └────────────┘                                          │
└──────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────┐
│  Query: SELECT * FROM table WHERE id = 1                 │
│  ┌────────────┐                                          │
│  │ IndexScan  │  ← Use index to find row                 │
│  └────────────┘                                          │
└──────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────┐
│  Query: SELECT * FROM t1 JOIN t2 ON t1.id = t2.id        │
│  ┌──────────────┐                                        │
│  │  Hash Join   │  ← Join two tables                     │
│  ├──────┴───────┤                                        │
│  │              │                                        │
│ ┌▼────────┐  ┌─▼────────┐                                │
│ │SeqScan  │  │ SeqScan  │  ← Scan both tables            │
│ │   t1    │  │    t2    │                                │
│ └─────────┘  └──────────┘                                │
└──────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────┐
│  Query: SELECT COUNT(*) FROM table                       │
│  ┌──────────────┐                                        │
│  │  Aggregate   │  ← Aggregate function                  │
│  └──────┬───────┘                                        │
│         │                                                │
│    ┌────▼─────┐                                          │
│    │ SeqScan  │  ← Scan table                            │
│    └──────────┘                                          │
└──────────────────────────────────────────────────────────┘
```

## Comparison: Parse Tree vs Query Tree vs Plan Tree

```
Parse Tree (Raw AST - syntax)
┌─────────────────────────────┐
│ SelectStmt                  │  ← "What the SQL says"
│   targetList:               │
│     ResTarget               │
│       val: A_Const          │  ← Just "a constant"
│         val: Integer(1)     │
│   fromClause: NIL           │
│   whereClause: NIL          │
└─────────────────────────────┘

Query Tree (Analyzed - semantics)
┌─────────────────────────────┐
│ Query                       │  ← "What the SQL means"
│   commandType: CMD_SELECT   │
│   targetList:               │
│     TargetEntry             │
│       expr: Const           │  ← Type-checked constant
│         consttype: INT4     │  ← We know it's an integer
│         constvalue: 1       │
│         constlen: 4         │
│   rtable: []                │  ← No tables referenced
│   jointree: FromExpr        │
└─────────────────────────────┘

Plan Tree (Execution plan)
┌─────────────────────────────┐
│ PlannedStmt                 │  ← "How to execute"
│   planTree: Result          │
│     type: T_Result          │
│     startup_cost: 0.00      │  ← Cost estimates
│     total_cost: 0.01        │
│     plan_rows: 1            │  ← Expected rows
│     plan_width: 4           │  ← Row width in bytes
│     targetlist:             │
│       TargetEntry           │
│         expr: Const(1)      │  ← What to compute
└─────────────────────────────┘
```

## Cost Calculation Example

```
For "SELECT 1":
┌──────────────────────────────────────┐
│ Result Node                          │
│                                      │
│ Costs:                               │
│   startup_cost  = 0.00               │  ← No setup needed
│   total_cost    = 0.01               │  ← Minimal work
│   plan_rows     = 1                  │  ← Returns 1 row
│   plan_width    = 4                  │  ← 4 bytes (INT4)
│                                      │
│ Why so cheap?                        │
│ • No table access                    │
│ • No index lookups                   │
│ • Just evaluate constant             │
│ • Most efficient plan possible       │
└──────────────────────────────────────┘

For comparison, a SeqScan:
┌──────────────────────────────────────┐
│ SeqScan on pg_class                  │
│                                      │
│ Costs:                               │
│   startup_cost  = 0.00               │
│   total_cost    = 18.50              │  ← Much higher!
│   plan_rows     = 450                │
│   plan_width    = 265                │
│                                      │
│ Includes:                            │
│ • Disk I/O (seq_page_cost × pages)   │
│ • CPU processing (cpu_tuple_cost)    │
│ • Memory operations                  │
└──────────────────────────────────────┘
```

---

**Use these diagrams on a whiteboard or slides during your presentation!**
