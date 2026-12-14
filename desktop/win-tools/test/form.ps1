# aide-win 시험용 창: 입력칸, 누르면 제목이 바뀌는 버튼, 체크 상자, 긴 목록
Add-Type -AssemblyName System.Windows.Forms
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Aide Test Window'
$form.Width = 420; $form.Height = 360
$box = New-Object System.Windows.Forms.TextBox
$box.Name = 'note'; $box.AccessibleName = 'Note'; $box.Left = 10; $box.Top = 10; $box.Width = 380
$btn = New-Object System.Windows.Forms.Button
$btn.Text = 'Press me'; $btn.Left = 10; $btn.Top = 40; $btn.Width = 120
$btn.Add_Click({ $form.Text = 'Clicked' })
$chk = New-Object System.Windows.Forms.CheckBox
$chk.Text = 'Toggle me'; $chk.Left = 150; $chk.Top = 42
$list = New-Object System.Windows.Forms.ListBox
$list.Left = 10; $list.Top = 80; $list.Width = 380; $list.Height = 200
1..200 | ForEach-Object { [void]$list.Items.Add("Row $_") }
$form.Controls.AddRange(@($box, $btn, $chk, $list))
[void]$form.ShowDialog()
