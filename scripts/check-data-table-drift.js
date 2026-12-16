#!/usr/bin/env node
// Read-only check to run just before an L08_Data_Tables apply. Run it in AWS
// CloudShell in the prod account (us-east-1):
//
//   node check-data-table-drift.js [pipeline role ARN]
//
// It changes nothing. The data tables are CloudFormation stacks, and
// CloudFormation does not see console edits: when the apply creates a column
// or row that was already added (or renamed) in the console, the stack update
// fails with 409 "Attribute already exists" (PHASE2_CHANGES section 24.5 and
// section 26 item 9).
//
// For PROMPT-DATATABLE and CustomerNumberDataTable it compares what the stack
// last created (its current template), the live table, and what the repo CSV
// creates (the lists below), then prints each console edit that would fail the
// apply ("FIX") and the step that puts it back. Column renames are also printed
// as CLI commands; read them before running them.
//
// With the role ARN it also asks the IAM policy simulator whether the pipeline
// role may change and delete the tables. The ARN is not printed.
'use strict';

const { execFileSync } = require('child_process');

const REGION = 'us-east-1';
const ACCOUNT_ID = '142737100710';
const INSTANCE_ID = '038f5870-4736-492f-a821-92ff04bae910';
const INSTANCE_ARN = `arn:aws:connect:${REGION}:${ACCOUNT_ID}:instance/${INSTANCE_ID}`;

// What the apply creates: the column names and keys of the repo CSVs
// (feauture-prod-v2, 2026-12-10). Update these lists when a CSV changes.
const PROMPT = {
  title: 'BTSGSD-PROD-US-PROMPT-DATATABLE',
  stack: 'BTSGSD-PROD-US-SurveyDataTable',
  keyColumn: 'Language',
  // modules-prod/connect-data-table: "Record" + key without - and _.
  recordId: (key) => `Record${key.replace(/[-_]/g, '')}`,
  // modules-prod/connect-data-table/assets/prompt/data.csv
  columns: [
    'Language', 'Bot_Outage_Message', 'callback_1', 'callback_2', 'callback_3',
    'callback_confirmed', 'callback_error', 'callback_InvalidNumber',
    'callback_retryMessage', 'Closing', 'Dissat', 'error_message_2',
    'ff_unverified_message', 'FieldForce_Transfer', 'Global_r_1', 'Global_r_2',
    'Global_t_1', 'Global_t_2', 'Guard_Recovery_Message', 'Hold_Announcement',
    'hr_Transfer', 'liveAgent_transfer_message', 'Medcom_Transfer',
    'OpeningPrompt', 'OpeningPrompt_Not_Matched', 'playprompt_1',
    'QA_Announcement', 'Queue_Unavailable_Message', 'queueErrorMessage',
    'QueueMenu', 'QueuePositionDetails', 'sureveyFlow_error',
    'surveyAnnouncement', 'surveyBot_initialize', 'SurveyGreeting',
    'SurveyQuestion1', 'SurveyQuestion2a', 'SurveyQuestion2b', 'SurveyQuestion3',
    'TechSpot_Handoff', 'tryAgain', 'Veeva_transfer', 'Verify_Intro_Message',
    'VM_instruction_Survey', 'VM_message', 'voicemail_confirmation',
    'voicemail_errorMessage', 'voicemail_queueFlow', 'voiceMailModuleError',
    'voiceMailSaved', 'Welcome_Greeting',
  ],
  keys: ['en-US', 'es-ES', 'es-MX', 'fr-CA', 'pt-BR', 'pt-PT'],
};

const CUSTOMER_NUMBER = {
  title: 'BTSGSD-PROD-US-CustomerNumberDataTable',
  stack: 'BTSGSD-PROD-US-CustomerNumberDataTable-v3',
  // The old stack (-v2) drifted (row keys and columns edited in the console);
  // the apply deletes it before it creates the -v3 stack.
  oldStack: 'BTSGSD-PROD-US-CustomerNumberDataTable-v2',
  keyColumn: 'system_phonenumber',
  // modules-prod/v2v-connect-data-table: "Record" + key without the leading +.
  recordId: (key) => `Record${key.replace(/^\+/, '')}`,
  // environments/prod-us/metadata/data-tables/customer_number.csv (keys
  // without the leading ', which the module strips)
  columns: [
    'system_phonenumber', 'amazon_speaking_engine', 'amazon_speaking_style',
    'amazon_voice', 'country', 'fieldforce_helpdesk', 'hr_contact',
    'language_code', 'language_name', 'medcom_contact', 'Region', 'veeva_contact',
  ],
  keys: [
    '+14406911471', '+14406911543', '+18001485151', '+18002524415',
    '+18004078577', '+18336980331', '+1833698332', '+18552692014',
    '+18663806011', '+18883361367', '+50321366339', '+5068005596002',
    '+50769789714', '+5180077559', '+528000835964', '+548002661683',
    '+558000474521', '+56800395181', '+5718000128353', '+576014192633',
    '+588001003532',
  ],
};

// Stack statuses CloudFormation can update from.
const UPDATABLE = new Set([
  'CREATE_COMPLETE', 'UPDATE_COMPLETE', 'UPDATE_ROLLBACK_COMPLETE',
  'IMPORT_COMPLETE', 'IMPORT_ROLLBACK_COMPLETE',
]);

// Data table actions of an L08 apply (create, update, delete).
const CONNECT_ACTIONS = [
  'CreateDataTable', 'DescribeDataTable', 'DeleteDataTable',
  'CreateDataTableAttribute', 'UpdateDataTableAttribute', 'DeleteDataTableAttribute',
  'BatchCreateDataTableValue', 'BatchUpdateDataTableValue', 'BatchDeleteDataTableValue',
  'UpdateDataTablePrimaryValues',
].map((action) => `connect:${action}`);

// Compares the stack template, the live table and the repo CSV lists.
// Returns info lines, fixes (console edits that fail the apply) and problems.
function analyse({ template, liveColumns, liveKeys, table }) {
  const resources = Object.entries((template && template.Resources) || {});
  const stackColumns = resources
    .filter(([, r]) => r.Type === 'AWS::Connect::DataTableAttribute')
    .map(([, r]) => r.Properties.Name);
  const stackRows = new Map(resources
    .filter(([, r]) => r.Type === 'AWS::Connect::DataTableRecord')
    .map(([id, r]) => [id, r.Properties.DataTableRecord.PrimaryValues[0].AttributeValue]));
  const repoRows = new Map(table.keys.map((key) => [table.recordId(key), key]));
  const stackKeys = new Set(stackRows.values());
  const stackCols = new Set(stackColumns);
  const repoCols = new Set(table.columns);
  const repoKeys = new Set(table.keys);
  const liveCols = new Set(liveColumns);
  const live = new Set(liveKeys);
  const result = {
    counts: {
      stack: [stackColumns.length, stackRows.size],
      live: [liveColumns.length, liveKeys.length],
      repo: [table.columns.length, table.keys.length],
    },
    info: [],
    fixes: [],
    problems: [],
  };

  for (const column of table.columns) {
    if (stackCols.has(column)) continue;
    if (liveCols.has(column)) result.fixes.push({ type: 'column', column });
    else result.info.push(`The apply creates column ${column}.`);
  }
  for (const column of stackColumns) {
    if (!repoCols.has(column)) {
      result.info.push(`The apply deletes the stack's column ${column}${liveCols.has(column) ? '' : ' (already gone from the table)'}.`);
    } else if (!liveCols.has(column)) {
      result.problems.push(`The stack's column ${column} is not in the table: it was renamed or deleted in the console. If it was renamed (see the columns added in the console), rename it back to ${column}. If it was deleted, the apply will probably fail.`);
    }
  }
  for (const column of liveColumns) {
    if (!stackCols.has(column) && !repoCols.has(column)) {
      result.info.push(`Column ${column} was added in the console; the apply leaves it alone.`);
    }
  }

  for (const [id, key] of repoRows) {
    const old = stackRows.get(id);
    if (old === undefined) {
      if (live.has(key)) result.fixes.push({ type: 'row-conflict', key });
      else result.info.push(`The apply adds row ${key}.`);
    } else if (old !== key) {
      if (live.has(key) && !live.has(old)) result.fixes.push({ type: 'row-back', key, old });
      else if (live.has(key)) result.fixes.push({ type: 'row-conflict', key });
      else if (live.has(old)) result.info.push(`The apply changes the key ${old} to ${key}.`);
      else result.problems.push(`The stack's row ${old} is not in the table (the apply changes its key to ${key}). If its key was changed in the console, change it back to ${old}. If it was deleted, the apply will probably fail.`);
    } else if (!live.has(key)) {
      result.problems.push(`The stack's row ${key} is not in the table: it was changed or deleted in the console. If its key was changed, change it back to ${key}. If it was deleted, the apply will probably fail.`);
    }
  }
  for (const [id, key] of stackRows) {
    if (!repoRows.has(id)) {
      result.info.push(`The apply deletes row ${key}${live.has(key) ? '' : ' (already gone from the table)'}.`);
    }
  }
  for (const key of liveKeys) {
    if (!stackKeys.has(key) && !repoKeys.has(key)) {
      result.info.push(`Row ${key} was added in the console; the apply leaves it alone.`);
    }
  }
  return result;
}

function shellQuote(value) {
  return /^[A-Za-z0-9_@%+=:,./-]+$/.test(value) ? value : `'${value.replace(/'/g, `'\\''`)}'`;
}

// The update-data-table-attribute call that renames a column. It is not a
// patch: every property is sent again, as describe-data-table-attribute gives it.
function renameCommand(tableId, attribute, newName) {
  const args = [
    'aws', 'connect', 'update-data-table-attribute', '--region', REGION,
    '--instance-id', INSTANCE_ID, '--data-table-id', tableId,
    '--attribute-name', attribute.Name, '--name', newName,
    '--value-type', attribute.ValueType,
  ];
  if (attribute.Description) args.push('--description', attribute.Description);
  args.push(attribute.Primary ? '--primary' : '--no-primary');
  if (attribute.Validation && Object.keys(attribute.Validation).length > 0) {
    args.push('--validation', JSON.stringify(attribute.Validation));
  }
  return args.map(shellQuote).join(' ');
}

class AwsError extends Error {}

let redact = (text) => text;

function aws(args) {
  try {
    const out = execFileSync('aws', [...args, '--region', REGION, '--output', 'json'], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
      maxBuffer: 64 * 1024 * 1024,
      env: { ...process.env, AWS_PAGER: '' },
    });
    return out.trim() ? JSON.parse(out) : null;
  } catch (error) {
    if (error instanceof SyntaxError) throw new AwsError(`aws ${args.slice(0, 2).join(' ')}: output is not JSON`);
    const message = String(error.stderr || error.message).trim();
    throw new AwsError(redact(message));
  }
}

// The stack, or null when it does not exist.
function describeStack(name) {
  try {
    return aws(['cloudformation', 'describe-stacks', '--stack-name', name]).Stacks[0];
  } catch (error) {
    if (/does not exist/.test(error.message)) return null;
    throw error;
  }
}

function tableIdOf(stack) {
  const output = (stack.Outputs || []).find((o) => o.OutputKey === 'DataTableArn');
  if (output) return output.OutputValue.split('/').pop();
  const resources = aws(['cloudformation', 'describe-stack-resources', '--stack-name', stack.StackName]).StackResources;
  const table = resources.find((r) => r.ResourceType === 'AWS::Connect::DataTable');
  return table && table.PhysicalResourceId ? table.PhysicalResourceId.split('/').pop() : null;
}

function liveTable(tableId) {
  const base = ['--instance-id', INSTANCE_ID, '--data-table-id', tableId];
  const attributes = aws(['connect', 'list-data-table-attributes', ...base]).Attributes || [];
  const rows = aws(['connect', 'list-data-table-primary-values', ...base]).PrimaryValuesList || [];
  return { attributes, rows };
}

let fixCount = 0;
let problemCount = 0;
const line = (text = '') => console.log(text ? `  ${text}` : '');
const fix = (text) => { fixCount += 1; console.log(`\n  FIX ${fixCount}: ${text}`); };
const problem = (text) => { problemCount += 1; console.log(`\n  PROBLEM: ${text}`); };

function checkStack(table, stack) {
  if (!UPDATABLE.has(stack.StackStatus)) {
    problem(`The stack is ${stack.StackStatus}; CloudFormation cannot update it in this status.`);
    return null;
  }
  const tableId = tableIdOf(stack);
  if (!/^[0-9a-f-]{36}$/.test(tableId || '')) {
    problem('Could not read the table ID from the stack.');
    return null;
  }
  line(`Table ID: ${tableId}`);
  let template = aws(['cloudformation', 'get-template', '--stack-name', stack.StackName]).TemplateBody;
  if (typeof template === 'string') template = JSON.parse(template);
  const { attributes, rows } = liveTable(tableId);
  const liveKeys = rows.map((row) => {
    const values = row.PrimaryValues || [];
    const value = values.find((v) => v.AttributeName === table.keyColumn) || values[0] || {};
    return value.Value;
  });
  const result = analyse({ template, liveColumns: attributes.map((a) => a.Name), liveKeys, table });
  const [stackCols, stackRows] = result.counts.stack;
  const [liveCols, liveRows] = result.counts.live;
  const [repoCols, repoRows] = result.counts.repo;
  line(`Columns: stack ${stackCols}, table ${liveCols}, repo CSV ${repoCols}. Rows: stack ${stackRows}, table ${liveRows}, repo CSV ${repoRows}.`);
  for (const text of result.info) line(`- ${text}`);

  const liveNames = new Set(attributes.map((a) => a.Name));
  for (const item of result.fixes) {
    if (item.type === 'column') {
      const newName = `${item.column}_old`;
      if (liveNames.has(newName)) {
        fix(`Column ${item.column} was added (or renamed) in the console, and the apply creates it. Rename it in the console (${table.title} > Attributes); ${newName} is taken, so pick another name.`);
        continue;
      }
      fix(`Column ${item.column} was added (or renamed) in the console, and the apply creates it. In the console (${table.title} > Attributes), rename ${item.column} to ${newName}. The apply then creates ${item.column} again, with the values from the repo CSV. Or run:`);
      try {
        const attribute = aws(['connect', 'describe-data-table-attribute', '--instance-id', INSTANCE_ID,
          '--data-table-id', tableId, '--attribute-name', item.column]).Attribute;
        line();
        line(`  ${renameCommand(tableId, attribute, newName)}`);
      } catch (error) {
        line(`(describe-data-table-attribute failed, use the console: ${error.message})`);
      }
    } else if (item.type === 'row-back') {
      fix(`The ${table.keyColumn} of row ${item.old} was changed to ${item.key} in the console. In the console (${table.title} > Values), change it back to ${item.old}. The apply then changes it to ${item.key} itself.`);
    } else {
      fix(`Row ${item.key} is already in the table (added or renamed in the console), and the apply creates it. In the console (${table.title} > Values), change its ${table.keyColumn} to ${item.key}_old, or delete the row.`);
    }
  }
  for (const text of result.problems) problem(text);
  return tableId;
}

function checkPrompt() {
  const table = PROMPT;
  const stack = describeStack(table.stack);
  console.log(`\n== ${table.title} (stack ${table.stack}: ${stack ? stack.StackStatus : 'does not exist'})`);
  if (!stack) {
    problem('The stack does not exist; the apply would create a second table with the same name.');
    return [];
  }
  const tableId = checkStack(table, stack);
  return tableId ? [tableId] : [];
}

function checkCustomerNumber(tables) {
  const table = CUSTOMER_NUMBER;
  console.log(`\n== ${table.title}`);
  const stack = describeStack(table.stack);
  const old = describeStack(table.oldStack);
  line(`Stack ${table.stack}: ${stack ? stack.StackStatus : 'does not exist'}`);
  line(`Old stack ${table.oldStack}: ${old ? old.StackStatus : 'does not exist'}`);
  const ids = [];
  const stackTableId = stack ? checkStack(table, stack) : null;
  if (stackTableId) ids.push(stackTableId);

  let oldTableId = null;
  if (old) {
    oldTableId = tableIdOf(old);
    line(`Old stack's table ID: ${oldTableId || 'unknown'}`);
    if (oldTableId) ids.push(oldTableId);
    if (old.StackStatus === 'DELETE_FAILED') {
      const events = aws(['cloudformation', 'describe-stack-events', '--stack-name', old.StackName, '--max-items', '300'])
        .StackEvents.filter((e) => e.ResourceStatus === 'DELETE_FAILED').slice(0, 5);
      if (events.length) line('Last delete failures:');
      for (const e of events) line(`  ${e.Timestamp} ${e.LogicalResourceId}: ${e.ResourceStatusReason || ''}`);
      const left = aws(['cloudformation', 'describe-stack-resources', '--stack-name', old.StackName])
        .StackResources.filter((r) => r.ResourceStatus !== 'DELETE_COMPLETE');
      line(`Resources not deleted yet: ${left.length} (${left.slice(0, 5).map((r) => `${r.LogicalResourceId} ${r.ResourceStatus}`).join(', ')}${left.length > 5 ? ', ...' : ''})`);
    }
    if (stack) {
      problem('Both stacks exist. The apply only knows the -v3 stack; the old one has to be deleted separately. Send this output before applying.');
    } else {
      line();
      line('No console change needed for this table: the apply deletes the old stack and its table');
      line('(console edits go with it), then creates the -v3 stack, which builds the table again from');
      line('the repo CSV, with a new table ID. The pipeline role must be allowed to delete the table');
      line('(see the role check). Apply L12c right after L08: Main-IB still points at the old table ID.');
    }
  } else if (!stack) {
    line('Neither stack exists: the apply creates the -v3 stack and a new table.');
  }

  if (!stack) {
    // A table with this name that the old stack does not own blocks the create.
    const others = tables.filter((t) => t.Name === table.title && t.Id !== oldTableId);
    for (const t of others) {
      problem(`Table ${t.Name} (${t.Id}) exists outside the stacks; creating the -v3 stack would fail on the name.`);
    }
  }
  return ids;
}

function checkRole(roleArn, tableIds) {
  console.log('\n== Pipeline role (IAM policy simulator)');
  line("It checks the role's own policies; an SCP deny would not show here.");
  for (const tableId of [...new Set(tableIds)]) {
    try {
      const results = aws(['iam', 'simulate-principal-policy', '--policy-source-arn', roleArn,
        '--action-names', ...CONNECT_ACTIONS, '--resource-arns', `${INSTANCE_ARN}/data-table/${tableId}`])
        .EvaluationResults;
      const denied = results.filter((r) => r.EvalDecision !== 'allowed');
      line(`Table ${tableId}: ${denied.length ? `not allowed: ${denied.map((r) => `${r.EvalActionName} (${r.EvalDecision})`).join(', ')}` : 'all data table actions allowed'}`);
    } catch (error) {
      line(`Table ${tableId}: simulation failed: ${error.message}`);
    }
  }
}

function main() {
  const roleArn = process.argv[2] || '';
  redact = roleArn ? (text) => text.split(roleArn).join('<pipeline role>') : (text) => text;
  fixCount = 0;
  problemCount = 0;
  console.log(`Data table drift check (read-only), ${new Date().toISOString()}`);
  let tables;
  try {
    const account = aws(['sts', 'get-caller-identity']).Account;
    if (account !== ACCOUNT_ID) {
      console.error(`Wrong account ${account}; run this in the prod account ${ACCOUNT_ID}.`);
      process.exit(2);
    }
    tables = aws(['connect', 'list-data-tables', '--instance-id', INSTANCE_ID]).DataTableSummaryList || [];
  } catch (error) {
    console.error(/Invalid choice/.test(error.message)
      ? 'This AWS CLI has no Connect data table commands; update the AWS CLI.'
      : error.message);
    process.exit(2);
  }
  console.log(`Account ${ACCOUNT_ID}, instance ${INSTANCE_ID}, ${tables.length} data tables.`);

  const tableIds = [];
  for (const check of [checkPrompt, () => checkCustomerNumber(tables)]) {
    try {
      tableIds.push(...check());
    } catch (error) {
      if (!(error instanceof AwsError) && !(error instanceof SyntaxError)) throw error;
      problem(`AWS call failed: ${error.message}`);
    }
  }
  if (roleArn) checkRole(roleArn, tableIds);

  console.log('\n== Result');
  if (fixCount === 0 && problemCount === 0) {
    line('Nothing in the tables conflicts with the apply.');
    return;
  }
  line(`${fixCount} console edit(s) to put back (FIX), ${problemCount} problem(s) to look at (PROBLEM).`);
  if (fixCount > 0) {
    line('Do the FIX steps just before you approve the apply: until it finishes, the flows do not');
    line('find the renamed columns or keys. Then run this script again: it should print no FIX.');
  }
  process.exitCode = 1;
}

module.exports = { analyse, renameCommand, shellQuote, main, PROMPT, CUSTOMER_NUMBER };

if (require.main === module) main();
