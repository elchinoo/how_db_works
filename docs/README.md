# PostgreSQL v17 Internals - Query Execution Path Demo

A comprehensive debugging setup for teaching PostgreSQL internals, focusing on tracing the complete execution path of SQL queries from connection to response.

## 🎯 Purpose

This project is designed for educational presentations about PostgreSQL v17 internals. It provides an interactive debugging experience that walks through all stages of query execution, from parsing to result delivery.

## 📚 Contents

- **`debug.sh`** - Main LLDB debugging script with visual output and detailed comments
- **`setup_demo.sh`** - Helper script to verify setup and prepare for demo
- **`runbook.sh`** - PostgreSQL build and initialization script
- **`QUERY_PATH_GUIDE.md`** - Comprehensive visual guide to query execution stages
- **`CHEAT_SHEET.md`** - Quick reference for presentation

## 🚀 Quick Start

### 1. Build PostgreSQL with Debug Symbols

```bash
./runbook.sh
```

This will:
- Configure PostgreSQL v17 with debug symbols (`-O0 -g3 -ggdb`)
- Compile with assertions enabled
- Initialize a data directory
- Start the PostgreSQL server

### 2. Verify Setup

```bash
./setup_demo.sh
```

This checks:
- ✓ PostgreSQL is built with debug symbols
- ✓ Server is running
- ✓ LLDB debugger is available
- ✓ Permissions are correct (especially on macOS)

### 3. Run the Demo

**Terminal 1** - Start psql:
```bash
./build/bin/psql -d postgres
```

**Terminal 2** - Start the debugger:
```bash
./debug.sh
```

**Terminal 1** - Execute the query:
```sql
SELECT 1;
```

The debugger will automatically walk through all 8 stages of query execution!

## 📊 The 8 Stages of Query Execution

```
1. 🚀 Connection & Query Reception (exec_simple_query)
2. 📖 Parsing (pg_parse_query → raw_parser)
3. 🔍 Analysis & Rewrite (parse_analyze → QueryRewrite)
4. 🧠 Planning (standard_planner)
5. 🚪 Portal Creation (PortalStart)
6. ⚡ Execution (ExecutorRun → ExecProcNode)
7. 📤 Result Formatting (printtup)
8. 🧹 Cleanup (ExecutorFinish/ExecutorEnd)
```

## 🎓 What You'll Learn

### Core Concepts
- How PostgreSQL processes a query from start to finish
- The difference between Parse Tree, Query Tree, and Plan Tree
- How the cost-based optimizer works
- Memory management with palloc/pfree contexts
- The PostgreSQL wire protocol

### Key Functions Traced
- `exec_simple_query()` - Entry point
- `pg_parse_query()` - Parser
- `parse_analyze()` - Semantic analysis
- `QueryRewrite()` - Rule system
- `standard_planner()` - Optimizer
- `ExecutorRun()` - Executor
- `ExecResult()` - Result node (for SELECT 1)

### Data Structures
- `RawStmt` - Raw parse tree node
- `Query` - Analyzed query tree
- `PlannedStmt` - Execution plan
- `Portal` - Execution context
- `TupleTableSlot` - Row holder

## 🔧 Requirements

### Software
- PostgreSQL 17.6 source code (included in `postgresql-17.6/`)
- LLDB debugger (comes with Xcode on macOS)
- GCC or Clang compiler
- Standard Unix tools (make, etc.)

### macOS Specific
If you're on macOS and LLDB can't attach to processes:
- Option 1: Run with sudo: `sudo ./debug.sh`
- Option 2: Disable SIP (not recommended): Boot to Recovery, run `csrutil disable`
- Option 3: Sign the debugger (more complex, see Apple docs)

## 📖 Documentation

### For Presenters
- **`QUERY_PATH_GUIDE.md`** - Complete visual guide with ASCII diagrams
- **`CHEAT_SHEET.md`** - Quick reference for during presentation
- Both documents include:
  - Detailed explanations of each stage
  - Key variables to inspect
  - Source file locations
  - Teaching tips
  - Troubleshooting advice

### For Students
- Well-commented `debug.sh` script with explanations at each step
- Visual output with colors and separators
- Clear stage boundaries
- Example queries to try

## 🎬 Presentation Tips

### Before the Demo
1. Run `./setup_demo.sh` to verify everything works
2. Practice once to familiarize yourself with the flow
3. Have the cheat sheet open on a second screen
4. Prepare backup screenshots in case of issues

### During the Demo
1. Start with the visual diagram from QUERY_PATH_GUIDE.md
2. Explain the 8 stages before diving into code
3. Use a large terminal font (18-24pt)
4. Pause between stages for questions
5. Show both the debugger output and the source code

### Advanced Topics
After covering "SELECT 1", try these queries:
- `SELECT 1 + 1;` - Expression evaluation
- `SELECT now();` - Function calls
- `SELECT * FROM pg_class LIMIT 1;` - Table scans
- `SELECT COUNT(*) FROM pg_class;` - Aggregation
- Join queries - Multiple plan nodes

## 🐛 Troubleshooting

### LLDB Won't Attach
```bash
# Try with sudo
sudo ./debug.sh

# Check process exists
ps aux | grep postgres | grep idle

# Verify debug symbols
dwarfdump build/bin/postgres | head -20
```

### Breakpoint Not Hit
```bash
# In LLDB, check if symbol exists
(lldb) br set -n exec_simple_query
(lldb) br list

# Try regex
(lldb) br set -r ".*exec_simple.*"
```

### Can't See Variable Values
```bash
# Check compilation flags
./build/bin/pg_config --configure

# Should include: --enable-debug --enable-cassert
# CFLAGS should include: -O0 -g3 -ggdb

# If not, edit runbook.sh and rebuild
```

### Query Hangs in Debugger
- Press `Ctrl+C` in LLDB terminal
- Type `cont` to continue execution
- Or type `quit` to detach

## 📁 Project Structure

```
pginternals/
├── debug.sh              # Main debugging script (LLDB commands)
├── setup_demo.sh         # Setup verification script
├── runbook.sh            # Build and initialize PostgreSQL
├── QUERY_PATH_GUIDE.md   # Complete visual guide
├── CHEAT_SHEET.md        # Quick reference
├── README.md             # This file
│
├── postgresql-17.6/      # PostgreSQL source code
├── build/                # Compiled binaries
│   └── bin/
│       ├── postgres      # Server binary (with debug symbols)
│       ├── psql          # Client
│       └── ...
│
└── pgdata/               # Data directory
    ├── postgresql.conf
    ├── log/
    └── ...
```

## 🎯 Learning Path

### Beginner Level
1. Run `debug.sh` with "SELECT 1"
2. Follow along with the 8 stages
3. Observe how data structures change
4. Read QUERY_PATH_GUIDE.md

### Intermediate Level
1. Try different queries (expressions, functions, simple SELECTs)
2. Examine variables at each breakpoint
3. Compare parse trees, query trees, and plans
4. Explore source files mentioned in output

### Advanced Level
1. Add custom breakpoints for specific functions
2. Trace complex queries (joins, subqueries, CTEs)
3. Compare plan changes with different settings
4. Modify PostgreSQL source and observe changes
5. Examine memory context hierarchies

## 🔗 Additional Resources

### Official Documentation
- [PostgreSQL Documentation](https://www.postgresql.org/docs/17/)
- [Developer FAQ](https://wiki.postgresql.org/wiki/Developer_FAQ)
- [Source Code Browser](https://doxygen.postgresql.org/)

### Books and Guides
- **PostgreSQL 14 Internals** by Egor Rogov
- **The Internals of PostgreSQL** - http://www.interdb.jp/pg/
- **Hacking PostgreSQL** - Various blog posts and talks

### Tools
- **EXPLAIN** - Show query plans
- **auto_explain** - Automatically log slow query plans
- **pg_stat_statements** - Query performance statistics
- **pgAdmin** - Visual EXPLAIN plans

## 🤝 Contributing

Feel free to improve this educational material:
- Add more example queries
- Improve documentation
- Add more breakpoints for specific areas
- Create visualization scripts

## 📝 License

This is educational material. PostgreSQL source code is under the PostgreSQL License.

## ✨ Credits

Created for teaching PostgreSQL internals to students and database enthusiasts.

---

**Happy debugging and teaching! 🎓🐘**

For questions during your presentation, remember:
- "Let's set a breakpoint and see!" is always a good answer
- `p (char*)nodeToString((Node*)something)` shows internal structures
- When in doubt, use `bt` to see where you are
- The source code is your best documentation
