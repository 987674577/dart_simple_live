$p=[Environment]::GetEnvironmentVariable('Path','User')
if(-not $p){$p=''}
if($p -notlike '*D:\tools\nuget*'){[Environment]::SetEnvironmentVariable('Path',($p.TrimEnd(';')+';D:\tools\nuget'),'User')}
[Environment]::SetEnvironmentVariable('NUGET_PACKAGES','D:\Nuget\packages','User')
New-Item -ItemType Directory -Force -Path 'D:\Nuget\packages' | Out-Null
Write-Output ('USERPATH=' + [Environment]::GetEnvironmentVariable('Path','User'))
Write-Output ('NUGET_PACKAGES=' + [Environment]::GetEnvironmentVariable('NUGET_PACKAGES','User'))