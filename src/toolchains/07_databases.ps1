# ==============================================================================
# Category 7: Databases & SQL Engines (Silent Custom-Dir Installers + Portable)
# ==============================================================================

return @{
    MenuKey     = '7'
    CategoryId  = 'databases'
    Name        = 'Databases & SQL Engines'
    Description = 'PostgreSQL, MariaDB, MongoDB Community, SQLite, DuckDB'
    Toolchains  = @(
        @{
            Id                = 'postgresql'
            Aliases           = @('postgres', 'psql', 'pg')
            Name              = 'PostgreSQL'
            Summary           = 'Official EnterpriseDB PostgreSQL (silent unattended installer + optional Portable ZIP)'
            FolderName        = 'PostgreSQL'
            CheckExe          = 'bin\psql.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\psql.exe', 'bin\pg_ctl.exe')
            DataSubDirs       = @('pgdata')
            PortableEnv       = [ordered]@{
                PGDATA = '{data_dir}\pgdata'
            }
            StripSingleTopDir = $true
            Tags              = @('database', 'sql', 'postgres', 'postgresql', 'rdbms')
            UninstallMatch    = @{
                DisplayNames = @('^PostgreSQL\s+\d')
                WingetIds    = @('PostgreSQL.PostgreSQL.19', 'PostgreSQL.PostgreSQL.18', 'PostgreSQL.PostgreSQL.17', 'PostgreSQL.PostgreSQL.16')
                ScoopNames   = @('postgresql')
                ChocoNames   = @('postgresql', 'postgresql17', 'postgresql16')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-PostgreSqlRelease -Kind 'exe' -Version $Version -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-PostgreSqlRelease -Kind 'zip' -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'mariadb'
            Aliases           = @('mysql')
            Name              = 'MariaDB'
            Summary           = 'Official MariaDB Server (silent MSI + optional Portable ZIP + SHA-256)'
            FolderName        = 'MariaDB'
            CheckExe          = 'bin\mariadb.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\mariadb.exe', 'bin\mariadbd.exe')
            DataSubDirs       = @('datadir')
            StripSingleTopDir = $true
            Tags              = @('database', 'sql', 'mariadb', 'mysql', 'rdbms')
            UninstallMatch    = @{
                DisplayNames = @('^MariaDB\s+\d')
                WingetIds    = @('MariaDB.Server')
                ScoopNames   = @('mariadb')
                ChocoNames   = @('mariadb')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-MariaDbRelease -Kind 'msi' -Version $Version -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-MariaDbRelease -Kind 'zip' -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'mongodb'
            Aliases           = @('mongo', 'mongod')
            Name              = 'MongoDB Community Server'
            Summary           = 'Official MongoDB Community Server (silent MSI + optional Portable ZIP + SHA-256)'
            FolderName        = 'MongoDB'
            CheckExe          = 'bin\mongod.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\mongod.exe')
            DataSubDirs       = @('db', 'log')
            StripSingleTopDir = $true
            Tags              = @('database', 'nosql', 'mongodb', 'document')
            UninstallMatch    = @{
                DisplayNames = @('^MongoDB\s+\d')
                WingetIds    = @('MongoDB.Server')
                ScoopNames   = @('mongodb')
                ChocoNames   = @('mongodb')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-MongoDbRelease -Kind 'msi' -Version $Version -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-MongoDbRelease -Kind 'zip' -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'sqlite'
            Aliases           = @('sqlite3')
            Name              = 'SQLite CLI Tools'
            Summary           = 'Official sqlite.org Windows CLI tools (sqlite3, sqldiff, sqlite3_analyzer ZIP)'
            FolderName        = 'SQLite'
            CheckExe          = 'sqlite3.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('sqlite3.exe')
            DataSubDirs       = @('dbs')
            StripSingleTopDir = $true
            Tags              = @('database', 'sql', 'sqlite', 'embedded', 'cli')
            UninstallMatch    = @{
                DisplayNames = @('^SQLite\b')
                WingetIds    = @('SQLite.SQLite')
                ScoopNames   = @('sqlite')
                ChocoNames   = @('sqlite')
            }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-SqliteZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'duckdb'
            Aliases           = @('duck')
            Name              = 'DuckDB CLI'
            Summary           = 'In-process analytical SQL database CLI (official Windows ZIP + SHA-256)'
            FolderName        = 'DuckDB'
            CheckExe          = 'duckdb.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('duckdb.exe')
            DataSubDirs       = @('dbs')
            StripSingleTopDir = $true
            Tags              = @('database', 'sql', 'olap', 'analytics', 'duckdb', 'parquet')
            UninstallMatch    = @{
                DisplayNames = @('^DuckDB\b')
                WingetIds    = @('DuckDB.cli')
                ScoopNames   = @('duckdb')
                ChocoNames   = @('duckdb')
            }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'duckdb/duckdb' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^duckdb-cli-windows-amd64\.zip$'
                    arm64 = '^duckdb-cli-windows-arm64\.zip$'
                }
            }
        }
    )
}
