# ================================================================================
# LLDB COMMANDS FOR QUERY EXECUTION PIPELINE DEMONSTRATION
# ================================================================================
# 
# Query being analyzed:
# SELECT id, nome, email FROM demo_pessoas WHERE nome LIKE 'Tiago%' AND status = 'ativo' ORDER BY created_at DESC LIMIT 10;
# 
# ================================================================================
# PHASE 1: INITIAL SETUP - SET ALL BREAKPOINTS
# ================================================================================

# Attach to postgres process
lldb -p <PID>

# Set breakpoints for the complete query execution pipeline
br set -n exec_simple_query
br set -n pg_parse_query
br set -n pg_analyze_and_rewrite_fixedparams
br set -n pg_plan_queries
br set -n standard_planner
br set -n create_plan
br set -n ExecutorRun

# Continue to let the process run until query is executed in psql
c

================================================================================
PHASE 2: EXEC_SIMPLE_QUERY - Entry Point
================================================================================

# Now in psql, execute the query. You'll hit exec_simple_query first

# Show the raw query string that just arrived
p query_string

# Show the message type and portal name
fr v

# Show the query string more cleanly
p (char *)query_string

# Continue to next breakpoint (pg_parse_query)
c

================================================================================
PHASE 3: PG_PARSE_QUERY - Parsing the SQL Text
================================================================================

# You're now in pg_parse_query - this converts SQL text to parse tree

# Show the query string being parsed
p query_string

# Show current local variables
fr v

# Step through to see the raw parser being called
n
n
n

# After raw_parser returns, we have the Abstract Syntax Tree (AST)
# In PostgreSQL 17, the variable is called raw_parsetree_list
p raw_parsetree_list

# THIS IS THE KEY COMMAND - Print the complete parse tree structure
p (char *)nodeToString((Node *)raw_parsetree_list)

# The output is one long line, but you can see the structure:
# - {RAWSTMT :stmt {SELECTSTMT
#   - :targetList (columns: id, nome, email)
#   - :fromClause (table: demo_pessoas)
#   - :whereClause (filters: nome LIKE 'Tiago%' AND status = 'ativo')
#   - :sortClause (ORDER BY created_at DESC)
#   - :limitCount (LIMIT 10)

# To make it more readable, you can look at just the SelectStmt inside the RawStmt wrapper
# This is shorter output, just the SELECT statement without the wrapper
p (char *)nodeToString((Node *)((RawStmt *)raw_parsetree_list->elements[0].ptr_value)->stmt)

# To inspect specific parts of the parse tree, use nodeToString on each field:
p (char *)nodeToString((Node *)((SelectStmt *)((RawStmt *)raw_parsetree_list->elements[0].ptr_value)->stmt)->targetList)
p (char *)nodeToString((Node *)((SelectStmt *)((RawStmt *)raw_parsetree_list->elements[0].ptr_value)->stmt)->fromClause)
p (char *)nodeToString((Node *)((SelectStmt *)((RawStmt *)raw_parsetree_list->elements[0].ptr_value)->stmt)->whereClause)
p (char *)nodeToString((Node *)((SelectStmt *)((RawStmt *)raw_parsetree_list->elements[0].ptr_value)->stmt)->sortClause)
p (char *)nodeToString((Node *)((SelectStmt *)((RawStmt *)raw_parsetree_list->elements[0].ptr_value)->stmt)->limitCount)

# TEACHING POINT: This is SYNTAX only - names are just strings, not resolved yet
# "demo_pessoas" hasn't been looked up in pg_class
# "nome", "email" haven't been verified as actual columns
# That semantic resolution happens next in pg_analyze_and_rewrite

# Continue to next phase
c

================================================================================
PHASE 4: PG_ANALYZE_AND_REWRITE - Semantic Analysis
================================================================================

# Now in pg_analyze_and_rewrite_fixedparams
# This phase:
# - Resolves table/column names
# - Checks permissions
# - Applies query rewrite rules
# - Transforms parse tree to query tree

# Show all local variables
fr v

# Step through the analysis to get to where 'query' is set
n
n
n
n
n


# Check if 'query' variable exists now
fr v query

# Print the analyzed query tree - THIS IS THE KEY OUTPUT
p (char *)nodeToString((Node *)query)

# This Query structure contains:
# - commandType (CMD_SELECT = 1)
# - rtable (range table entries - tables with OIDs resolved: relid 16424)
# - targetList (resolved column references with types and varattno)
# - jointree (WHERE clause as qualification expressions)
# - sortClause (resolved ORDER BY with sort operators)
# - limitCount (LIMIT expression)


# To see individual parts with nodeToString (shows actual content):
p (char *)nodeToString((Node *)query->rtable)
p (char *)nodeToString((Node *)query->targetList)
p (char *)nodeToString((Node *)query->jointree)
p (char *)nodeToString((Node *)query->sortClause)
p (char *)nodeToString((Node *)query->limitCount)

# TEACHING POINT: Compare this to the parse tree from Phase 3
# Parse Tree: "demo_pessoas" is just a string
# Query Tree: relid 16424 - actual table OID from pg_class!
# Parse Tree: "nome" is just text
# Query Tree: VAR :varno 1 :varattno 2 - actual column reference with type info!

# Continue to planning
c

================================================================================
PHASE 5: PG_PLAN_QUERIES - Query Planning Coordinator
================================================================================

# In pg_plan_queries - coordinates planning for all queries in the list

# Show all local variables
fr v

# The parameter is called 'querytrees' in PostgreSQL 17
p querytrees

# Show the query string being planned
p query_string

# Print the Query tree that will be planned
p (char *)nodeToString((Node *)querytrees)

# TEACHING POINT: pg_plan_queries is just a coordinator
# It loops through each Query in the list and calls pg_plan_query
# The real planning work happens in standard_planner (next breakpoint)

# Step to see it call pg_plan_query for each query in the list
n
n
n

# Continue to the actual planner (standard_planner)
c

================================================================================
PHASE 6: STANDARD_PLANNER - The Heart of Query Optimization
================================================================================

# Now in standard_planner - this is where Postgres decides HOW to execute

# Show all local variables
fr v

# Show the query being planned
p (char *)nodeToString((Node *)parse)

# TEACHING POINT: The planner's job is to find the CHEAPEST way to execute this query
# It will consider multiple "paths" (strategies) and choose the one with lowest cost

# Step through to get past setup and into subquery_planner
# We need to step until subquery_planner completes and returns
n
n
n
# Go until subquery_planner returns:
#             415          /* primary planning entry point (may recurse for subqueries) */
#          -> 416          root = subquery_planner(glob, parse, NULL, false, tuple_fraction, NULL);

# Now check for root (PlannerInfo) and result
fr v

# The PlannerInfo 'root' contains all the planning state
# Look at the planning result after subquery_planner
p *root

# The simple_rel_array[1] contains info about our table (demo_pessoas)
p *root->simple_rel_array[1]

# MOST IMPORTANT: Print all the paths that were considered for this relation
p (char *)nodeToString((Node *)root->simple_rel_array[1]->pathlist)

# TEACHING POINT: This pathlist shows ALL strategies the planner considered:
# - SeqScan path (full table scan)
# - IndexScan paths (one for each usable index)
# Each path has a COST estimate - planner will choose the cheapest!

# Look at the cheapest path that was chosen
p *root->simple_rel_array[1]->cheapest_total_path

# Show the key metrics of the cheapest path
p root->simple_rel_array[1]->cheapest_total_path->pathtype
p root->simple_rel_array[1]->cheapest_total_path->startup_cost
p root->simple_rel_array[1]->cheapest_total_path->total_cost
p root->simple_rel_array[1]->cheapest_total_path->rows

# Print the complete cheapest path structure
p (char *)nodeToString((Node *)root->simple_rel_array[1]->cheapest_total_path)

# WITHOUT INDEX you'll see:
# pathtype = T_SeqScan (value 1)
# Higher total_cost
# Needs a separate Sort node for ORDER BY

# WITH INDEX you'll see:
# pathtype = T_IndexScan (value 10)
# Lower total_cost
# No Sort needed if index matches ORDER BY

# TEACHING POINT: The planner chose this path because it has the LOWEST total_cost
# Cost is estimated based on:
# - Number of pages to read (I/O cost)
# - Number of tuples to process (CPU cost)
# - Whether data is already in the right order (avoids sort)

# Continue to create_plan to see this path converted to an executable plan
c

================================================================================
PHASE 7: CREATE_PLAN - Building the Execution Plan
================================================================================

# In create_plan - converting the best Path to a Plan

# Show the best path chosen by the planner
p *best_path

# Print the path structure to see the plan strategy
p (char *)nodeToString((Node *)best_path)

# Key things to look for:
# WITHOUT INDEX: You'll see a "SeqScan" path
# - pathtype = T_SeqScan
# - Followed by a Sort node
# - Then a Limit node

# WITH INDEX: You'll see an "IndexScan" or "IndexOnlyScan"
# - pathtype = T_IndexScan or T_IndexOnlyScan
# - May not need Sort if index matches ORDER BY

# Show the path cost
p best_path->startup_cost
p best_path->total_cost
p best_path->rows

# Step through plan creation
n
n
n
n

# After create_plan_recurse returns, show the plan
p *plan

# Print the complete plan tree
p (char *)nodeToString((Node *)plan)

# Continue to ExecutorRun breakpoint
c

# NOTE: You should now hit the ExecutorRun breakpoint
# If you're still in another function, type 'c' again until you reach ExecutorRun

================================================================================
PHASE 8: EXECUTORRUN - Executing the Plan
================================================================================

# You should now be in ExecutorRun - verify with backtrace
bt

# Show all local variables
fr v

# Show the query descriptor structure
p *queryDesc

# Show the operation type
p queryDesc->operation

# Show the complete PlannedStmt being executed - THIS IS THE FINAL PLAN
p (char *)nodeToString((Node *)queryDesc->plannedstmt)

# This PlannedStmt shows the COMPLETE execution plan with all nodes:
# - Limit (top node, returns only 10 rows)
# - Sort (if needed for ORDER BY)
# - SeqScan or IndexScan (depending on what planner chose)
# - Filter conditions (WHERE clauses)

# Look at just the plan tree (the actual operations to execute)
p (char *)nodeToString((Node *)queryDesc->plannedstmt->planTree)

# Show the execution state
p *queryDesc->estate

# TEACHING POINT: Now the plan is being EXECUTED
# The executor walks the plan tree recursively
# Each node type has its own executor function:
# - ExecLimit for Limit nodes
# - ExecSort for Sort nodes  
# - ExecSeqScan for SeqScan nodes
# - ExecIndexScan for IndexScan nodes
# Parent nodes pull tuples from child nodes until done

# At this point you can let it execute and return results
c

================================================================================
PHASE 9: COMPARING PLANS - WITHOUT vs WITH INDEX
================================================================================

# After the query completes, you're back in psql

# To compare plans, we need to run the same query again with different indexes

# SIMPLIFIED APPROACH: Just look at the cheapest path in standard_planner
# Clear all breakpoints and start fresh
br delete

# Set breakpoint at standard_planner for comparison
br set -f planner.c -l 422
c

# You're now in create_plan frame - verify with backtrace
n
bt
fr v

# Verify you're in standard_planner now
bt
fr v

# ===== EXAMINE STATISTICS AND COSTS WITHOUT INDEX =====

# Look at the base table relation (not final_rel which is the top-level)
# root->simple_rel_array[1] contains the actual table statistics
p *root->simple_rel_array[1]

# First, look at table statistics (from pg_class, updated by ANALYZE)
p root->simple_rel_array[1]->tuples
p root->simple_rel_array[1]->pages
p root->simple_rel_array[1]->rows

# TEACHING POINT: These statistics drive cost estimates
# tuples = total rows in table (pg_class.reltuples)
# pages = disk pages (pg_class.relpages)  
# rows = estimated rows after WHERE filters

# Show what paths were considered for the BASE TABLE (not final_rel)
p (char *)nodeToString((Node *)root->simple_rel_array[1]->pathlist)

# Examine each path to understand cost calculation
p root->simple_rel_array[1]->pathlist->length

# Get the first path and examine its costs (direct access)
p ((Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)->pathtype
p ((Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)->startup_cost
p ((Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)->total_cost
p ((Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)->rows

# TEACHING POINT: SeqScan cost formula
# total_cost = (pages * seq_page_cost) + (tuples * cpu_tuple_cost) + filter_cost
# seq_page_cost = 1.0 (default), cpu_tuple_cost = 0.01 (default)

# Show the cheapest path chosen for the base table
p root->simple_rel_array[1]->cheapest_total_path->pathtype
p root->simple_rel_array[1]->cheapest_total_path->total_cost
p (char *)nodeToString((Node *)root->simple_rel_array[1]->cheapest_total_path)

# WITHOUT INDEX you'll see:
# pathtype = T_SeqScan (value 1)
# Higher total_cost (e.g., ~26.78)
# Only ONE path available (SeqScan)

# Also look at best_path in create_plan frame
down
p best_path->pathtype
p best_path->total_cost

# Let it finish and clear breakpoints
br delete
c

# ========== NOW CREATE THE INDEX ==========
# In psql, create the index:
# CREATE INDEX idx_demo_pessoas_status_nome_createdat 
#     ON demo_pessoas (status, nome text_pattern_ops, created_at DESC);

# Execute the SAME query again in psql
# This time we want to catch BEFORE path pruning happens
# Set breakpoint at add_path which shows path comparison
br set -n add_path
c

# You'll hit add_path multiple times - it's called for each path considered
# Check what paths are being compared:
bt
p new_path->pathtype
p new_path->total_cost
p new_path->rows
p (char *)nodeToString((Node *)new_path)

# FIRST PATH: You should see T_SeqScan with cost ~26
# This is the sequential scan path

# Continue to see next path being added
c

# SECOND PATH: Check if this is IndexScan
p new_path->pathtype
p new_path->total_cost
p new_path->rows
p (char *)nodeToString((Node *)new_path)

# You should see T_IndexPath with cost ~17 - CHEAPER than SeqScan!
# This is where the planner COMPARES and may PRUNE the expensive SeqScan

# Continue to see if there are more paths (e.g., IndexScan on PK)
c
p new_path->pathtype
p new_path->total_cost
p (char *)nodeToString((Node *)new_path)

# TEACHING MOMENT:
# add_path() is called for EACH candidate path
# Inside add_path(), it compares new_path with existing paths in pathlist
# If new_path is DOMINATED (more expensive, same result), it's rejected
# If new_path DOMINATES existing paths, those are PRUNED
# Result: Only non-dominated paths remain in final pathlist

# After seeing paths added, continue to create_plan
br delete
br set -n create_plan
c

# Go up to standard_planner
up
bt
fr v

# ===== EXAMINE STATISTICS AND COSTS WITH INDEX =====

# Check base table statistics (same as before)
p root->simple_rel_array[1]->tuples
p root->simple_rel_array[1]->pages
p root->simple_rel_array[1]->rows

# Show what paths were considered WITH index for the BASE TABLE
p (char *)nodeToString((Node *)root->simple_rel_array[1]->pathlist)

# Check how many paths the planner has now
p root->simple_rel_array[1]->pathlist->length

# ===== EXAMINE THE WINNING PATH =====
# After add_path() pruning, only the best path(s) remain

# Path 0: The surviving path (only examine if length >= 1)
p (Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value
p ((Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)->pathtype
p ((Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)->total_cost
p ((Path *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)->rows
p (char *)nodeToString((Node *)root->simple_rel_array[1]->pathlist->elements[0].ptr_value)

# TEACHING POINT - What path types might you see:
# T_SeqScan (335): Sequential scan - ~26 cost
# T_IndexPath (349): Simple index scan - ~17-20 cost
# T_BitmapHeapScan (346): Bitmap heap scan - ~16 cost (BEST for this query!)
#
# BitmapHeapScan is chosen when:
# - Multiple index conditions can be combined (status = 'ativo' AND nome LIKE 'Tiago%')
# - It builds a bitmap of matching pages, then fetches heap tuples efficiently
# - More efficient than IndexScan for queries matching multiple rows per page
# - Reduces random I/O by fetching pages in heap order

# ONLY examine elements[1] if length >= 2 (otherwise it's garbage 0x7f7f...)
# Check length first before trying to access additional paths

# If length >= 2, examine Path 1 (alternative path not pruned)
# p (Path *)root->simple_rel_array[1]->pathlist->elements[1].ptr_value
# p ((Path *)root->simple_rel_array[1]->pathlist->elements[1].ptr_value)->pathtype
# p ((Path *)root->simple_rel_array[1]->pathlist->elements[1].ptr_value)->total_cost

# TEACHING POINT about Path Pruning:
# If length = 1, PostgreSQL PRUNED all other paths during add_path() calls!
# What happened:
# 1. add_path() called with SeqScan (cost ~26)
# 2. add_path() called with BitmapHeapScan (cost ~16.21)
# 3. BitmapHeapScan dominates SeqScan (same result, lower cost)
# 4. SeqScan is REMOVED from pathlist
# 5. Result: Only BitmapHeapScan remains
#
# This is "path dominance optimization" - why keep expensive dominated paths?
# Memory saved, planning faster, but we saw the comparison in add_path()!

# Compare what we saw in add_path() vs final pathlist:
# DURING add_path():
#   - First call: SeqScan added (cost ~26)
#   - Second call: BitmapHeapScan added (cost ~16.21), SeqScan pruned
# FINAL pathlist:
#   - length = 1
#   - elements[0] = BitmapHeapScan (cost 16.21) - THE WINNER!
#
# Comparison to WITHOUT index (from Phase 9 earlier):
# WITHOUT index: SeqScan cost ~26.78
# WITH index: BitmapHeapScan cost ~16.21
# Savings: 10.57 cost units (38% cheaper!)
# WHY cheaper: Index filters early, fewer heap fetches, better I/O pattern

# Verify this is the cheapest_total_path
p root->simple_rel_array[1]->cheapest_total_path->pathtype
p root->simple_rel_array[1]->cheapest_total_path->total_cost
p (char *)nodeToString((Node *)root->simple_rel_array[1]->cheapest_total_path)

# KEY INSIGHTS FOR STUDENTS:
# 1. Planner generated MULTIPLE candidate paths (we saw them in add_path):
#    - SeqScan: cost ~26
#    - BitmapHeapScan: cost ~16.21
# 2. Each path was compared using cost model (total_cost calculation)
# 3. Dominated paths were PRUNED immediately (SeqScan eliminated)
# 4. Only non-dominated paths kept in final pathlist
# 5. Same query, same data, but new index = cheaper execution path!
#
# The demonstration showed the FULL decision process:
# - Path generation (add_path breakpoint showed each candidate)
# - Cost comparison (saw costs as paths were added)
# - Path pruning (length=1 shows dominated paths removed)
# - Final selection (cheapest_total_path points to winner)

# Also look at best_path in create_plan frame
down
p best_path->pathtype
p best_path->total_cost

# Let it finish
br delete
c

================================================================================
PHASE 10: SUMMARY - What We Learned
================================================================================

# The key phases you've walked through:

# 1. EXEC_SIMPLE_QUERY - Entry point, receives SQL text
# 2. PG_PARSE_QUERY - Creates Abstract Syntax Tree (parse tree)
# 3. PG_ANALYZE_AND_REWRITE - Resolves names, types (query tree)
# 4. PG_PLAN_QUERIES - Coordinates planning
# 5. STANDARD_PLANNER - The brain! Considers all paths, picks cheapest
# 6. CREATE_PLAN - Converts path to executable plan
# 7. EXECUTORRUN - Executes the plan, returns results

# Key insights demonstrated:

# STATISTICS MATTER:
# - pg_class stores tuples, pages (updated by ANALYZE)
# - Planner uses these to estimate costs
# - Same statistics, different paths → different costs

# COSTS DRIVE DECISIONS:
# - Each path has startup_cost and total_cost
# - SeqScan: (pages * seq_page_cost) + (tuples * cpu_tuple_cost)
# - IndexScan: index I/O + selective table I/O
# - Planner picks the CHEAPEST total_cost

# WHY ADDING AN INDEX CHANGES THE PLAN:
# - WITHOUT index: only SeqScan path available
# - WITH index: SeqScan + IndexScan paths available
# - IndexScan has LOWER cost (filters early, fewer rows)
# - Planner switches to cheaper path automatically

# TREE STRUCTURE:
# - Parse tree (syntax) → Query tree (semantics) → Plan tree (execution)
# - Parent nodes pull tuples from child nodes
# - Executor walks tree recursively

# You can now explain to students:
# ✓ How PostgreSQL processes a query from SQL text to results
# ✓ Why statistics are critical (ANALYZE your tables!)
# ✓ How the planner makes decisions (cost-based)
# ✓ Why indexes change query plans (new cheaper paths)
# ✓ How to use lldb to explore PostgreSQL internals

================================================================================
CLEAN EXIT
================================================================================

# To finish and return control to psql:
c

# To detach lldb without killing postgres:
detach

# Or to remove all breakpoints and continue:
br delete
c

================================================================================
NARRATIVE POINTS FOR STUDENTS
================================================================================

1. QUERY ARRIVES (exec_simple_query)
   - Raw SQL string enters PostgreSQL
   - This is the entry point for simple queries

2. PARSING (pg_parse_query)
   - SQL text → Parse Tree (Abstract Syntax Tree)
   - Validates SQL syntax
   - Creates RawStmt, SelectStmt structures
   - NO semantic meaning yet, just structure

3. ANALYSIS (pg_analyze_and_rewrite_fixedparams)
   - Parse Tree → Query Tree
   - Resolves names (tables, columns)
   - Checks permissions and types
   - Applies rewrite rules
   - Creates Query structure with resolved references

4. PLANNING (standard_planner)
   - Query Tree → Plan Tree
   - This is where the "BRAIN" works
   - Considers ALL possible ways to execute
   - Costs each alternative (I/O, CPU, memory)
   - WITHOUT INDEX: SeqScan + Sort + Limit (high cost)
   - WITH INDEX: IndexScan + Limit (low cost, no sort needed)
   - Chooses the CHEAPEST path

5. PLAN CREATION (create_plan)
   - Path → Executable Plan
   - Converts abstract "Path" nodes to concrete "Plan" nodes
   - Allocates resources
   - Sets up filter conditions, sort keys, etc.

6. EXECUTION (ExecutorRun)
   - Plan Tree → Results
   - Walks the plan tree recursively
   - Each node type has its own executor (ExecSeqScan, ExecIndexScan, etc.)
   - Returns rows to client

WHY TREES?
- Trees represent nested operations naturally
- Parent nodes consume output from child nodes
- Easy to represent alternatives and compare costs
- Plan tree can be executed recursively (node by node)

HOW THE TREE LOOKS:
WITHOUT INDEX:
    Limit (top)
      └─ Sort (ORDER BY created_at DESC)
           └─ SeqScan (demo_pessoas)
                └─ Filter (nome LIKE 'Tiago%' AND status = 'ativo')

WITH INDEX:
    Limit (top)
      └─ IndexScan (idx_demo_pessoas_status_nome_createdat)
           └─ IndexQual (status = 'ativo' AND nome >= 'Tiago')
           └─ IndexOrderBy (created_at DESC) - already satisfied by index order!

KEY INSIGHT: Same SQL, different execution plan, because planner has more options!

================================================================================
