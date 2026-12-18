# Installs Cela on the work machine, in Windows PowerShell 5.1 or later, with no administrator:
#
#   irm https://raw.githubusercontent.com/aalma-share/cela-install/main/install.ps1 | iex
#
# Cela's own repository is private. This makes a key that only this machine has, shows its
# public half, waits while the owner adds it there, and brings the newest version with that
# key alone. Run again, it uses the key already there. Everything goes in the folder cela, in
# the user's own folder.

# All of it is one block, so nothing runs when only a part of it arrived.
& {
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $false
    $repository = 'aalma-share/cela'
    $address = "git@github.com:$repository.git"

    $cela = Join-Path $env:USERPROFILE 'cela'
    $keys = Join-Path $cela 'keys'
    $key = Join-Path $keys 'program'
    $slashed = $keys.Replace('\', '/')

    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Host 'Cela needs Git for Windows, and it is not on this machine'
        return
    }
    $version = [string](git version)
    if ([version]($version -replace '^\D*(\d+\.\d+).*$', '$1') -lt [version]'2.32') {
        Write-Host "Cela needs git 2.32 or later, and this is $version"
        return
    }
    if ($slashed -match '[$`"!]' -or $slashed.Contains("'")) {
        Write-Host "The path $keys has a character that git cannot be given"
        return
    }

    $null = New-Item -ItemType Directory -Force -Path $keys
    # GitHub's published host keys: git talks to no one else.
    $known = @(
        'github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl'
        'github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg='
        'github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk='
    )
    [IO.File]::WriteAllText((Join-Path $keys 'known_hosts'), ($known -join "`n") + "`n")
    [IO.File]::WriteAllText((Join-Path $keys 'no-settings'), '')

    $show = $false
    if (-not (Test-Path -LiteralPath $key)) {
        $maker = (Get-Command ssh-keygen -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        if (-not $maker) {
            $git = (Get-Command git | Select-Object -First 1).Source
            $maker = Join-Path (Split-Path (Split-Path $git)) 'usr\bin\ssh-keygen.exe'
        }
        Start-Process -FilePath $maker -ArgumentList ('-q -t ed25519 -N "" -C program -f "' + $key + '"') -NoNewWindow -Wait
        $show = $true
    }
    if (-not (Test-Path -LiteralPath "$key.pub")) {
        Write-Host "ssh-keygen did not make the key $key"
        return
    }

    # git goes by the key made here and by no setting of the machine's, the user's or the
    # folder's this window is in. What the window had set for git is put back at the end.
    $before = @(Get-ChildItem Env:GIT_*)
    try {
        $before | ForEach-Object { Remove-Item -LiteralPath "Env:$($_.Name)" }
        $env:GIT_TERMINAL_PROMPT = '0'
        $env:GIT_CONFIG_NOSYSTEM = '1'
        $env:GIT_CONFIG_GLOBAL = Join-Path $keys 'no-settings'
        $env:GIT_CEILING_DIRECTORIES = $cela
        $env:GIT_SSH_VARIANT = 'ssh'
        $env:GIT_SSH_COMMAND = "ssh -F none -o 'IdentityFile=`"$slashed/program`"' -o 'IdentitiesOnly=yes' -o 'IdentityAgent=none' -o 'BatchMode=yes' -o 'StrictHostKeyChecking=yes' -o 'UserKnownHostsFile=`"$slashed/known_hosts`"' -o 'GlobalKnownHostsFile=none' -o 'ConnectTimeout=20'"
        while ($true) {
            if ($show) {
                Write-Host ''
                Write-Host ([IO.File]::ReadAllText("$key.pub").Trim())
                Write-Host ''
                Write-Host 'This is the public half of the key of this machine. Open this page of GitHub:'
                Write-Host "https://github.com/$repository/settings/keys/new"
                Write-Host 'Paste it in Key, leave Allow write access unticked, and press Add key.'
                $null = Read-Host 'Press Enter here once it is added'
            }
            $tags = @(git -C $keys ls-remote --tags --refs --sort=-v:refname $address 'v*')
            if ($LASTEXITCODE -eq 0) { break }
            Write-Host 'GitHub did not answer with this key: what git said is above. Ctrl+C leaves it for later.'
            $show = $true
        }
        # Where an update looks.
        [IO.File]::WriteAllText((Join-Path $keys 'program.address'), $address)

        $newest = $tags | ForEach-Object { ($_ -split 'refs/tags/')[1] } | Where-Object { $_ -match '^v\d+\.\d+\.\d+$' } | Select-Object -First 1
        if (-not $newest) {
            Write-Host 'No version of Cela has been published yet'
            return
        }
        $folder = Join-Path $cela ('program\' + $newest.Substring(1))
        if (Test-Path -LiteralPath (Join-Path $folder 'installed')) {
            & (Join-Path $folder '.venv\Scripts\python.exe') -I -m base use
            return
        }
        if (Test-Path -LiteralPath $folder) {
            Remove-Item -LiteralPath $folder -Recurse -Force
        }
        git -c advice.detachedHead=false clone --quiet --template= --depth 1 --branch $newest $address $folder
        if ($LASTEXITCODE -ne 0) {
            Write-Host 'The program could not be brought: what git said is above'
            return
        }
        powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $folder 'install.ps1')
    } finally {
        Get-ChildItem Env:GIT_* | ForEach-Object { Remove-Item -LiteralPath "Env:$($_.Name)" }
        $before | ForEach-Object { Set-Item -LiteralPath "Env:$($_.Name)" -Value $_.Value }
    }
}
