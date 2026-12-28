// A behavior's Test tab: run the example innkeeper from its click, read what it
// says on the stage and in the chat, answer its questions, then Run again to
// start over.
// Offline: no fake server needed. The examples workspace is made before filming.
module.exports = async (L) => {
  const f = await L.session({id: '16-dry-run'});
  const ws = await L.examplesWorkspace(f.setup);
  const page = await f.start(`${L.SITE}/${ws}/list/behavior?show=conversations`);
  const h = L.human(f);
  await L.file(page, 'Innkeeper').waitFor();
  await page.waitForTimeout(1500);
  f.mark();
  await h.click(L.file(page, 'Innkeeper'), {after: 1200});
  await L.opened(page, 'Innkeeper');
  const test = page.getByRole('tabpanel', {name: 'Test'});
  await h.hover(test.getByRole('button', {name: /^Starts,/}), 700);
  const run = test.getByRole('button', {name: 'Run', exact: true});
  await h.click(run, {after: 1200});
  const chat = test.getByRole('list', {name: 'Chat'});
  await chat.getByRole('group', {name: 'Answers'}).waitFor();
  await h.result(2000);
  await h.click(chat.getByRole('button', {name: 'Heard any rumours?'}), {after: 1500});
  await h.result(1800);
  // Follow the newest question's first answer while the conversation keeps asking.
  for (let i = 0; i < 2; i++) {
    const answers = chat.getByRole('group', {name: 'Answers'}).last().getByRole('button');
    if (!(await answers.count())) break;
    await h.click(answers.first(), {after: 1500});
  }
  await h.hover(chat.getByRole('listitem').last(), 900);
  await h.result(1800);
  await h.click(run, {after: 1200});
  await h.result(1600);
  return L.finish(f, {closing: 'The innkeeper ran in the browser, answers and all'});
};
