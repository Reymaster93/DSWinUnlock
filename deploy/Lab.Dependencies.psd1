@{
    Engine = @{
        Name = 'DS4Windows_3.9.9_x64.zip'
        Url = 'https://github.com/schmaldeo/DS4Windows/releases/download/v3.9.9/DS4Windows_3.9.9_x64.zip'
        Sha256 = '70c4fe79ef63c039e603e298f73dc41a971a9884348288c8a7eb9dc739c4cb9f'
    }
    VisualCpp = @{
        Name = 'VC_redist.x64.exe'
        Url = 'https://aka.ms/vs/18/release/14.50.35719/VC_redist.x64.exe'
        Sha256 = '8995548dfffcde7c49987029c764355612ba6850ee09a7b6f0fddc85bdc5c280'
        Organization = 'Microsoft Corporation'
        MinimumVersion = '14.50.35719.0'
        Arguments = '/install /quiet /norestart'
        UninstallArguments = '/uninstall /quiet /norestart'
        RegistrationName = '^Microsoft Visual C\+\+ .* Redistributable \(x64\) - 14\.50\.35719$'
        RegistrationVersion = '^14\.50\.35719(?:\.0)?$'
    }
    DesktopRuntime = @{
        Name = 'windowsdesktop-runtime-8.0.34-win-x64.exe'
        Url = 'https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/8.0.34/windowsdesktop-runtime-8.0.34-win-x64.exe'
        Sha256 = '37aa8a02acc1973ddd7e3de993a02007ccef26b48fa35b09d087fa8ab4602795'
        Organization = 'Microsoft Corporation'
        MinimumVersion = '8.0.34'
        Arguments = '/install /quiet /norestart'
        UninstallArguments = '/uninstall /quiet /norestart'
        RegistrationName = '^Microsoft Windows Desktop Runtime - 8\.0\.34 \(x64\)$'
        RegistrationVersion = '^8\.0\.34(?:\.\d+)?$'
    }
    ViGEmBus = @{
        Name = 'ViGEmBus_1.22.0_x64_x86_arm64.exe'
        Url = 'https://github.com/nefarius/ViGEmBus/releases/download/v1.22.0/ViGEmBus_1.22.0_x64_x86_arm64.exe'
        Sha256 = '89220a7865076b342892f98865f3499fb7c4cfd673159e89d352c360fd014c6a'
        Organization = 'Nefarius Software Solutions e.U.'
        DriverVersion = '1.21.442.0'
        Arguments = '/exenoui /qn /norestart'
        UninstallArguments = '/exenoui /noprereqs /x // /qn /norestart'
        RegistrationName = '^(ViGEm Bus Driver|Nefarius Virtual Gamepad Emulation Bus Driver)$'
        RegistrationVersion = '^(?:1\.22\.0|1\.21\.442)(?:\.0)?$'
    }
    HidHide = @{
        Name = 'HidHide_1.5.230_x64.exe'
        Url = 'https://github.com/nefarius/HidHide/releases/download/v1.5.230.0/HidHide_1.5.230_x64.exe'
        Sha256 = 'f4bbbcb82e6258641b887c74bc81c4c5f66e4aa811808dfc304347687b7605f6'
        Organization = 'Nefarius Software Solutions e.U.'
        DriverVersion = '1.4.181.0'
        Arguments = '/exenoui /noprereqs /qn /norestart'
        UninstallArguments = '/exenoui /noprereqs /x // /qn /norestart'
        RegistrationName = '^HidHide(?: Drivers)?$'
        RegistrationVersion = '^1\.5\.230(?:\.0)?$'
    }
}
