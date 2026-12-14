// aide-win.exe --foreground 흉내: 인자를 그대로 보여 줌
const [flag, pid] = process.argv.slice(2);
if (process.env.FAKE_FG === 'slow') setTimeout(() => {}, 5000);
else if (process.env.FAKE_FG === 'junk') process.stdout.write('not json\n');
else process.stdout.write(JSON.stringify({ hwnd: 131072, pid: 4242, app: 'notepad', title: `메모 ${flag} ${pid}` }) + '\n');
