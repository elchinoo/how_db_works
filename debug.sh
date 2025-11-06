#!/bin/bash

################################################################################
# PostgreSQL v17 Query Execution Path - Manual Walkthrough Script
# 
# This script is meant to be executed STEP BY STEP
# Copy and paste each command into LLDB to see what's happening
#
# Query to trace: SELECT 1;
#
# THE 8 STAGES WE'LL EXPLORE:
# 1. Connection & Query Reception (exec_simple_query)
# 2. Parsing - SQL text → Parse Tree (pg_parse_query)
# 3. Analysis - Parse Tree → Query Tree (parse_analyze)
# 4. Rewrite - Apply rules/views (QueryRewrite)
# 5. Planning - Query Tree → Execution Plan (standard_planner)
# 6. Portal Creation - Setup execution context (PortalStart)
# 7. Execution - Run the plan (ExecutorRun)
# 8. Cleanup - Free resources (ExecutorFinish/End)
################################################################################

################################################################################
# PREPARATION (Do this before the demo)
################################################################################

# 1. Start PostgreSQL (in terminal 1)
# ./build/bin/pg_ctl -D pgdata start

# 2. Connect with psql (in terminal 2)
# ./build/bin/psql -d postgres

# 3. Find the PostgreSQL backend process for your connection
ps aux | grep postgres | grep test
# Look for a line like:
#   charly  12345  ... postgres: charly.batista postgres [local] idle
# The number (e.g., 12345) is the PID you need

# 4. Attach LLDB to that process (replace 12345 with your actual PID)
lldb -p 12345

################################################################################
# STAGE 1: CONNECTION & QUERY RECEPTION
################################################################################
# This is where PostgreSQL receives the SQL query from the client
# Function: exec_simple_query() in src/backend/tcop/postgres.c
# This is the main entry point for simple query protocol (not prepared statements)

# Set breakpoint at the entry point
br set -n exec_simple_query

# Continue execution - this waits for a query
cont

# >>> NOW GO TO PSQL AND EXECUTE: SELECT 1;

# ===== Once the breakpoint hits =====

# Show where we are in the code
frame info

# Show the call stack - how did we get here?
bt

# Print the SQL query string that was received
p query_string
# You should see: (const char *) $0 = 0x... "SELECT 1"

# Show the source code around our current location
source list

# Explain: "This function will orchestrate the entire query execution:
#   - First it calls the parser
#   - Then the analyzer
#   - Then the rewriter
#   - Then the planner
#   - Then the executor
#   Let's trace through each step!"

################################################################################
# STAGE 2: PARSING - Converting SQL Text to Parse Tree
################################################################################
# The parser converts the SQL string into a tree structure (Abstract Syntax Tree)
# Function: pg_parse_query() → raw_parser() → gram.y (bison grammar)
# Output: List of RawStmt nodes

# Set breakpoint at the parser
br set -n pg_parse_query

# Continue to the parser
cont

# We're now inside pg_parse_query()
# Show where we are
frame info
bt

# Look at the input query string
p query_string

# Let the parser finish its work
finish

# Now we're back in exec_simple_query() with the parse result
# Show the parsed statements
p parsetree_list

# Let's see the first parsed statement in detail
p *(RawStmt*)parsetree_list->head->data.ptr_value

# Use PostgreSQL's nodeToString() to pretty-print the parse tree
# This shows the internal representation of "SELECT 1"
p (char*)nodeToString((Node*)parsetree_list)

# Explain: "This is the PARSE TREE (or Abstract Syntax Tree)
#   It represents the SYNTAX of the query
#   Notice the structure: RAWSTMT → SELECTSTMT → targetList → A_CONST
#   It knows the structure but not yet the semantics (data types, etc.)"

################################################################################
# STAGE 3: ANALYSIS - Semantic Analysis & Type Checking
################################################################################
# The analyzer transforms the parse tree into a query tree
# It performs semantic analysis: type checking, name resolution, etc.
# Function: parse_analyze() → transformStmt()

# Set breakpoint at the analyzer
br set -n parse_analyze_fixedparams

# Continue to the analyzer
cont

# We're in parse_analyze_fixedparams()
frame info
bt

# Look at the input raw statement
frame variable parsetree
p *(RawStmt*)parsetree

# Look at the parse tree structure again
p (char*)nodeToString(((RawStmt*)parsetree)->stmt)

# Let the analyzer finish
finish

# Now we have a Query node (analyzed and type-checked)
# Show all local variables to find our result
frame variable

# Print the analyzed query tree
p (char*)nodeToString((Node*)query)

# Explain: "This is the QUERY TREE
#   Notice the differences from the parse tree:
#   - CONST instead of A_CONST (now we know it's a typed constant)
#   - consttype: 23 (that's the OID for INT4)
#   - The system has done semantic analysis and type resolution"

################################################################################
# STAGE 4: REWRITE - Apply Query Rewrite Rules
################################################################################
# The rewriter applies rules, views, RLS (Row Level Security), etc.
# Function: QueryRewrite()
# For "SELECT 1", no rules apply, so the query stays the same

# Set breakpoint at the rewriter
br set -n QueryRewrite

# Continue to the rewriter
cont

# We're in QueryRewrite()
frame info
bt

# Look at the input query
p (char*)nodeToString((Node*)parsetree)

# Let the rewriter finish
finish

# Check the result - it should be unchanged for SELECT 1
frame variable querytree_list
p (char*)nodeToString((Node*)querytree_list)

# Explain: "The rewriter handles views, rules, and RLS
#   For SELECT 1, there are no rules to apply
#   But for SELECT * FROM view_name, this is where view expansion happens"

################################################################################
# STAGE 5: PLANNING - Creating the Optimal Execution Plan
################################################################################
# The planner/optimizer creates the best execution plan
# This is the HEART of the query optimizer
# Functions: pg_plan_queries() → planner() → standard_planner()

# Set breakpoint at the main planning function
br set -n pg_plan_queries

# Continue to the planner
cont

# We're in pg_plan_queries()
frame info
bt

# Look at what we're about to plan
frame variable querytree_list
p (char*)nodeToString((Node*)querytree_list)

# Now let's go into the core optimizer
br set -n standard_planner

# Continue to standard_planner
cont

# We're now in the optimizer!
frame info
bt

# Look at the input Query node
p (char*)nodeToString((Node*)parse)

# Look at planner configuration
frame variable cursor_options
frame variable boundParams

# Explain: "This is where PostgreSQL decides HOW to execute the query
#   For complex queries, it will:
#   - Generate multiple possible plans (paths)
#   - Estimate costs for each plan
#   - Choose the cheapest plan
#   For SELECT 1, it's simple: just use a Result node"

# Let the planner finish
finish

# Now we have a PlannedStmt (the execution plan)
frame variable result
p (char*)nodeToString((Node*)result)

# Look at the plan tree structure
p result->planTree

# Check the plan type and costs
p result->planTree->type
p result->planTree->startup_cost
p result->planTree->total_cost
p result->planTree->plan_rows

# Explain: "This is the EXECUTION PLAN
#   - Plan node type: Result (T_Result)
#   - Cost is nearly zero (0.01) - very cheap!
#   - Expected rows: 1
#   For SELECT 1, we use a Result node because:
#   - No table access needed
#   - Just evaluate a constant expression
#   - Most efficient possible plan"

################################################################################
# STAGE 6: PORTAL CREATION - Setting Up Execution Context
################################################################################
# A Portal is created to manage the query execution
# Think of it like a cursor - it holds the execution state
# Function: PortalStart()

# Set breakpoint at portal creation
br set -n PortalStart

# Continue to PortalStart
cont

# We're in PortalStart()
frame info
bt

# Look at the portal structure
frame variable portal
p *portal
p portal->sourceText

# Look at the planned statement
p *portal->stmts->head->data.ptr_value

# Let portal initialization complete
finish

# Explain: "The Portal is the execution context
#   It holds:
#   - The SQL query text
#   - The execution plan
#   - Execution state (current position, etc.)
#   - Memory context for this query"

################################################################################
# STAGE 7: EXECUTION - Running the Plan
################################################################################
# This is where the plan actually executes and produces results
# Functions: ExecutorRun() → ExecutePlan() → ExecProcNode()

# Set breakpoint at executor start
br set -n ExecutorRun

# Continue to ExecutorRun
cont

# We're in ExecutorRun()
frame info
bt

# Look at the query descriptor
frame variable queryDesc
p *queryDesc
p queryDesc->operation

# Look at the plan we're executing
p (char*)nodeToString((Node*)queryDesc->plannedstmt->planTree)

# Look at the executor state
p queryDesc->estate

# Now let's trace into the execution loop
br set -n ExecutePlan

# Continue to ExecutePlan
cont

# We're in the main execution loop
frame info

# Look at execution parameters
frame variable estate
frame variable sendTuples
frame variable numberTuples

# For SELECT 1, the Result node will be executed
br set -n ExecResult

# Continue to ExecResult
cont

# We're executing the Result node!
frame info
bt

# Look at the Result node state
frame variable pstate
p *pstate

# Look at the target list (what we're computing)
p (char*)nodeToString((Node*)pstate->ps.plan->targetlist)

# Let it finish executing
finish

# Explain: "The Result node:
#   - Evaluates the target list expression (the constant 1)
#   - Creates a tuple (row) with that value
#   - Returns it to the executor
#   For table scans, we'd see SeqScan or IndexScan nodes instead"

# Continue to see the result being formatted
br set -n printtup

# Continue to printtup
cont

# We're formatting the result for the client
frame info

# Look at the tuple being sent
frame variable slot

# Let it finish
finish

# Explain: "printtup() formats the result according to the PostgreSQL protocol
#   - Converts internal format to wire format
#   - Adds message headers
#   - Sends to client over the socket"

################################################################################
# STAGE 8: CLEANUP - Freeing Resources
################################################################################
# Clean up executor state and free memory
# Functions: ExecutorFinish() → ExecutorEnd()

# Set breakpoint at cleanup
br set -n ExecutorFinish

# Continue to ExecutorFinish
cont

# We're cleaning up
frame info
bt

# Let it finish
finish

# Now the final cleanup
br set -n ExecutorEnd

# Continue to ExecutorEnd
cont

# Final cleanup
frame info
bt

# Let it complete
finish

# Explain: "Cleanup phase:
#   - Frees executor memory
#   - Closes any open relations/indexes
#   - Releases locks
#   - Drops the portal
#   PostgreSQL is now ready for the next query!"

################################################################################
# SUMMARY & NEXT STEPS
################################################################################

# Continue execution to let the query complete
cont

# Now the query is done!
# In psql, you should see:
#  ?column? 
# ----------
#         1

echo "
╔════════════════════════════════════════════════════════════╗
║              QUERY EXECUTION COMPLETE!                     ║
╚════════════════════════════════════════════════════════════╝

We traced through all 8 stages:
  1. ✓ Connection & Query Reception (exec_simple_query)
  2. ✓ Parsing - SQL → Parse Tree (pg_parse_query)
  3. ✓ Analysis - Parse Tree → Query Tree (parse_analyze)
  4. ✓ Rewrite - Apply rules (QueryRewrite)
  5. ✓ Planning - Query Tree → Plan (standard_planner)
  6. ✓ Portal Creation (PortalStart)
  7. ✓ Execution (ExecutorRun → ExecResult)
  8. ✓ Cleanup (ExecutorFinish/End)

KEY CONCEPTS:
  • Three Trees: Parse Tree → Query Tree → Plan Tree
  • Each tree represents a different level of abstraction
  • The optimizer chooses the most efficient execution plan
  • Memory is managed through memory contexts

TRY NEXT:
  • SELECT 1 + 1;              (expression evaluation)
  • SELECT now();              (function call)
  • SELECT * FROM pg_class LIMIT 1;  (table scan)
  
To exit LLDB: quit
"

################################################################################
# ADDITIONAL USEFUL COMMANDS
################################################################################

# If you want to explore more:

# List all breakpoints
# br list

# Delete a breakpoint
# br delete <number>

# Step into next function call
# step

# Step over to next line
# next

# Print any variable
# p variable_name

# Print with type casting
# p (TypeName*)pointer

# Use nodeToString for any Node
# p (char*)nodeToString((Node*)some_node)

# Show local variables
# frame variable

# Move up/down the call stack
# up
# down

# Show registers
# register read

# Evaluate expressions
# expr variable = value

# Continue execution
# cont

# Exit debugger
# quit

# We can print the current query string
p query_string

# We can peek at the source lines:
frame info
source list -n pg_parse_query

# Let's go back up to exec_simple_query
# The pg_parse_query() is a helper. The interesting orchestration happens in exec_simple_query(), which is frame #1 in our backtrace.
# Let's finish this function and drop back to the caller.
finish

# Now we should be in exec_simple_query(...) (postgres.c), just after parse returned a list of raw statements.
bt

# We can add new breakpoints at any time. For example, let's put breakpoints on the next major stages: 
br set -n pg_analyze_and_rewrite_fixedparams

continue

frame info
frame variable
p (RawStmt *) parsetree

# Hmmm, it only returns the pointer. Let's try to see what is inside the pointed address
p (char *) nodeToString(((RawStmt *)parsetree)->stmt)

next
p (char *) nodeToString((Node *) query)

next
p (char *) nodeToString((Node *) query)

next
frame variable querytree_list
p (char *) nodeToString((Node *) query)

# Very unlikely for SELECT 1;, but if it were, we could force-call the internal helpers right in lldb:
# p query = parse_analyze_fixedparams(((RawStmt *)parsetree)->stmt, query_string, paramTypes, numParams, queryEnv)
# p querytree_list = QueryRewrite(query)
# p (char *) nodeToString((Node *) querytree_list)

# Now let the query continue:

br set -n pg_parse_query
continue

# Inside : dump what’s being planned
# We’ll see a variable like querytrees or similar (we can check with frame variable):
frame variable
p (char *) nodeToString((Node *) querytree_list)

# That shows: “this is what we’re about to plan.”
# Let's step over the call to the real planner:
next
next
p (char *) nodeToString((Node *) querytree_list)

continue
