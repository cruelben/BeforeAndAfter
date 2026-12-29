# ============================================================
# INTERFACCIA - finestra unica WPF per fotografare e confrontare
# ------------------------------------------------------------
# Avvio: avvia.bat (doppio clic). Chiede i privilegi
# di amministratore, utili per la fotografia completa.
#
# Riusa gli script esistenti:
#   stato-sistema.ps1        -> scatta la fotografia e genera diff
#   spiega-confronto.ps1     -> confronto in parole semplici
#   crea-resoconto.ps1       -> prepara il testo per un'AI
#   verifica-virustotal.ps1  -> controllo online su VirusTotal
#                                (facoltativo, separato)
#   invia-gemini.ps1         -> invia resoconto.txt a Gemini
#                                (facoltativo, separato)
#
# Solo lettura: non modifica il sistema. Solo due funzioni
# fanno chiamate di rete, entrambe separate (pulsante
# dedicato) da stato-sistema.ps1: VirusTotal e Gemini.
# ============================================================

if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
    $psArgs = @("-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File", $MyInvocation.MyCommand.Path)
    Start-Process -FilePath "powershell.exe" -ArgumentList $psArgs -WindowStyle Hidden
    exit 0
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$photoDir        = Join-Path $scriptDir "fotografie"
$statoScript     = Join-Path $scriptDir "stato-sistema.ps1"
$spiegaScript    = Join-Path $scriptDir "spiega-confronto.ps1"
$resocontoScript = Join-Path $scriptDir "crea-resoconto.ps1"
$vtScript        = Join-Path $scriptDir "verifica-virustotal.ps1"
$geminiScript    = Join-Path $scriptDir "invia-gemini.ps1"

if (-not (Test-Path -LiteralPath $statoScript) -or -not (Test-Path -LiteralPath $spiegaScript) -or -not (Test-Path -LiteralPath $resocontoScript)) {
    [void][System.Windows.MessageBox]::Show(
        ("File mancanti in:`r`n{0}`r`n`r`nServono: stato-sistema.ps1, spiega-confronto.ps1 e crea-resoconto.ps1" -f $scriptDir),
        "Stato Sistema",
        [System.Windows.MessageBoxButton]::OK,
        [System.Windows.MessageBoxImage]::Error
    )
    exit 1
}

$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# ------------------------------------------------------------
# DEFINIZIONE FINESTRA WPF (XAML)
# ------------------------------------------------------------

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Stato Sistema - Fotografa e Confronta"
        Width="1040" Height="760"
        MinWidth="860" MinHeight="600"
        WindowStartupLocation="CenterScreen"
        Background="#F3F5F8"
        FontFamily="Segoe UI" FontSize="13"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
    <Window.Resources>
        <SolidColorBrush x:Key="CardBg" Color="#FFFFFF"/>
        <SolidColorBrush x:Key="CardBorder" Color="#DCE2EA"/>
        <SolidColorBrush x:Key="TextMain" Color="#1A2230"/>
        <SolidColorBrush x:Key="TextMuted" Color="#5F6B7A"/>
        <SolidColorBrush x:Key="AccentBlue" Color="#0F62FE"/>

        <Style x:Key="CardStyle" TargetType="Border">
            <Setter Property="Background" Value="{StaticResource CardBg}"/>
            <Setter Property="BorderBrush" Value="{StaticResource CardBorder}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CornerRadius" Value="8"/>
            <Setter Property="Padding" Value="14"/>
        </Style>

        <Style x:Key="PrimaryButton" TargetType="Button">
            <Setter Property="Background" Value="#0F62FE"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="14,7"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#0353E9"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#003EB8"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#C7D2E5"/>
                                <Setter Property="Foreground" Value="#F4F6FA"/>
                                <Setter Property="Cursor" Value="Arrow"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SecondaryButton" TargetType="Button">
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="Foreground" Value="#1A2230"/>
            <Setter Property="BorderBrush" Value="#CBD3DE"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="12,6"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#EFF3F8"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#E2E8F0"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#F6F8FA"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#E4E9F0"/>
                                <Setter Property="Foreground" Value="#9CA7B5"/>
                                <Setter Property="Cursor" Value="Arrow"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="TextBox">
            <Setter Property="Padding" Value="8,5"/>
            <Setter Property="BorderBrush" Value="#CBD3DE"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="Foreground" Value="#1A2230"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
        </Style>

        <Style TargetType="TabItem">
            <Setter Property="Padding" Value="14,7"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Foreground" Value="#5F6B7A"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TabItem">
                        <Border x:Name="bd" Padding="{TemplateBinding Padding}" Margin="0,0,6,0"
                                Background="Transparent" BorderBrush="Transparent" BorderThickness="0,0,0,2" Cursor="Hand">
                            <ContentPresenter ContentSource="Header" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsSelected" Value="True">
                                <Setter TargetName="bd" Property="BorderBrush" Value="#0F62FE"/>
                                <Setter Property="Foreground" Value="#0F62FE"/>
                            </Trigger>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#E9EEF5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="DataGrid">
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#E2E7EE"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="RowBackground" Value="#FFFFFF"/>
            <Setter Property="AlternatingRowBackground" Value="#F9FBFD"/>
            <Setter Property="GridLinesVisibility" Value="Horizontal"/>
            <Setter Property="HorizontalGridLinesBrush" Value="#EDF1F5"/>
            <Setter Property="HeadersVisibility" Value="Column"/>
            <Setter Property="IsReadOnly" Value="True"/>
            <Setter Property="AutoGenerateColumns" Value="False"/>
            <Setter Property="CanUserAddRows" Value="False"/>
            <Setter Property="CanUserDeleteRows" Value="False"/>
            <Setter Property="SelectionMode" Value="Single"/>
            <Setter Property="FontSize" Value="12.5"/>
        </Style>

        <Style TargetType="DataGridColumnHeader">
            <Setter Property="Background" Value="#F5F7FA"/>
            <Setter Property="Foreground" Value="#465264"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="10,7"/>
            <Setter Property="BorderBrush" Value="#E2E7EE"/>
            <Setter Property="BorderThickness" Value="0,0,0,1"/>
        </Style>

        <Style TargetType="DataGridCell">
            <Setter Property="Padding" Value="10,6"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="DataGridCell">
                        <Border Padding="{TemplateBinding Padding}" Background="{TemplateBinding Background}">
                            <ContentPresenter VerticalAlignment="Center"/>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
            <Style.Triggers>
                <Trigger Property="IsSelected" Value="True">
                    <Setter Property="Background" Value="#EBF2FF"/>
                    <Setter Property="Foreground" Value="#1A2230"/>
                </Trigger>
            </Style.Triggers>
        </Style>
    </Window.Resources>

    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <!-- RIGA 0: HEADER -->
        <Border Grid.Row="0" Style="{StaticResource CardStyle}" Padding="14,12" Margin="0,0,0,12">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>

                <StackPanel Grid.Column="0" VerticalAlignment="Center">
                    <TextBlock Text="Stato Sistema" FontSize="20" FontWeight="Bold" Foreground="#1A2230"/>
                    <TextBlock x:Name="lblCartella" Text="Fotografa e confronta lo stato del computer (solo lettura)" FontSize="12" Foreground="#5F6B7A" Margin="0,2,0,0"/>
                </StackPanel>

                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Border x:Name="bdAdmin" CornerRadius="12" Padding="10,4" Margin="0,0,8,0" Background="#E6F4EA">
                        <TextBlock x:Name="lblAdmin" Text="Amministratore: si" FontSize="12" FontWeight="SemiBold" Foreground="#137333"/>
                    </Border>
                    <Border CornerRadius="12" Padding="10,4" Margin="0,0,10,0" Background="#EEF2F8">
                        <TextBlock x:Name="lblConteggioFoto" Text="0 fotografie" FontSize="12" FontWeight="SemiBold" Foreground="#2C3E50"/>
                    </Border>
                    <Button x:Name="btnWhitelist" Style="{StaticResource SecondaryButton}" Content="Whitelist" Height="32" Margin="0,0,8,0"/>
                    <Button x:Name="btnApriCartella" Style="{StaticResource SecondaryButton}" Content="Apri cartella fotografie" Height="32"/>
                </StackPanel>
            </Grid>
        </Border>

        <!-- RIGA 1: AZIONI PRINCIPALI -->
        <Grid Grid.Row="1" Margin="0,0,0,12">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="340"/>
                <ColumnDefinition Width="12"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>

            <!-- CARD 1: FOTOGRAFA -->
            <Border Grid.Column="0" Style="{StaticResource CardStyle}">
                <Grid>
                    <Grid.RowDefinitions>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>

                    <TextBlock Grid.Row="0" Text="1. Nuova fotografia" FontSize="14" FontWeight="Bold" Foreground="#1A2230"/>
                    <TextBlock Grid.Row="1" Text="Salva una istantanea prima o dopo una modifica." FontSize="12" Foreground="#5F6B7A" Margin="0,2,0,10"/>

                    <Grid Grid.Row="2">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <TextBlock Grid.Column="0" Text="Etichetta:" VerticalAlignment="Center" Foreground="#465264" Margin="0,0,8,0"/>
                        <TextBox x:Name="txtEtichetta" Grid.Column="1" Text="istantanea" Height="34" Margin="0,0,8,0"/>
                        <Button x:Name="btnFoto" Grid.Column="2" Style="{StaticResource PrimaryButton}" Content="Scatta fotografia" Height="34"/>
                    </Grid>
                </Grid>
            </Border>

            <!-- CARD 2: CONFRONTA -->
            <Border Grid.Column="2" Style="{StaticResource CardStyle}">
                <Grid>
                    <Grid.RowDefinitions>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>

                    <StackPanel Grid.Row="0">
                        <TextBlock Text="2. Confronta fotografie" FontSize="14" FontWeight="Bold" Foreground="#1A2230"/>
                        <TextBlock Text="Scegli quali istantanee confrontare." FontSize="12" Foreground="#5F6B7A" Margin="0,2,0,10"/>
                    </StackPanel>

                    <Grid Grid.Row="2">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="12"/>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="10"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>

                        <TextBlock Grid.Column="0" Text="Prima:" VerticalAlignment="Center" Foreground="#465264" Margin="0,0,6,0"/>
                        <ComboBox x:Name="cmbPrima" Grid.Column="1" Height="34" DisplayMemberPath="Display" VerticalContentAlignment="Center"/>

                        <TextBlock Grid.Column="3" Text="Dopo:" VerticalAlignment="Center" Foreground="#465264" Margin="0,0,6,0"/>
                        <ComboBox x:Name="cmbDopo" Grid.Column="4" Height="34" DisplayMemberPath="Display" VerticalContentAlignment="Center"/>

                        <Button x:Name="btnConfronto" Grid.Column="6" Style="{StaticResource PrimaryButton}" Content="Confronta selezionate" Height="34"/>
                    </Grid>
                </Grid>
            </Border>
        </Grid>

        <!-- RIGA 2: SCHEDE CONTENUTO -->
        <Border Grid.Row="2" Style="{StaticResource CardStyle}" Padding="10">
            <TabControl x:Name="tabsMain" BorderThickness="0" Background="Transparent">

                <!-- TAB 1: RIEPILOGO CONFRONTO -->
                <TabItem Header="Riepilogo confronto">
                    <Grid Margin="4,10,4,4">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <!-- BANNER VERDETTO -->
                        <Border x:Name="bdVerdetto" Grid.Row="0" CornerRadius="8" Padding="14,12" Margin="0,0,0,12"
                                Background="#F5F7FA" BorderBrush="#DCE2EA" BorderThickness="1">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>

                                <StackPanel Grid.Column="0" VerticalAlignment="Center">
                                    <TextBlock x:Name="txtVerdettoTitolo" Text="Pronto per il confronto" FontSize="18" FontWeight="Bold" Foreground="#1A2230"/>
                                    <TextBlock x:Name="txtVerdettoSotto" Text="Premi 'Confronta' per analizzare le differenze tra due fotografie." FontSize="12.5" Foreground="#5F6B7A" Margin="0,3,0,0" TextWrapping="Wrap"/>
                                </StackPanel>

                                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center" Margin="12,0,0,0">
                                    <Button x:Name="btnDettagli" Style="{StaticResource SecondaryButton}" Content="Mostra dettagli tecnici" Height="32" Margin="0,0,8,0" IsEnabled="False"/>
                                    <Button x:Name="btnApriReport" Style="{StaticResource SecondaryButton}" Content="Apri report .md" Height="32" IsEnabled="False"/>
                                </StackPanel>
                            </Grid>
                        </Border>

                        <!-- DUE COLONNE: DA GUARDARE + AREE -->
                        <Grid Grid.Row="1">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="1.1*"/>
                                <ColumnDefinition Width="12"/>
                                <ColumnDefinition Width="1*"/>
                            </Grid.ColumnDefinitions>

                            <!-- COLONNA SINISTRA: DA GUARDARE PER PRIME -->
                            <Border Grid.Column="0" BorderBrush="#E2E7EE" BorderThickness="1" CornerRadius="6" Padding="10" Background="#FFFFFF">
                                <Grid>
                                    <Grid.RowDefinitions>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="*"/>
                                        <RowDefinition Height="Auto"/>
                                    </Grid.RowDefinitions>
                                    <TextBlock Grid.Row="0" Text="Da guardare per prime" FontSize="13.5" FontWeight="Bold" Foreground="#1A2230" Margin="0,0,0,8"/>
                                    <ListBox x:Name="lstAttenzioni" Grid.Row="1" BorderThickness="0" Background="Transparent"
                                             ScrollViewer.HorizontalScrollBarVisibility="Disabled">
                                        <ListBox.ItemContainerStyle>
                                            <Style TargetType="ListBoxItem">
                                                <Setter Property="Padding" Value="6,5"/>
                                                <Setter Property="Margin" Value="0,0,0,4"/>
                                                <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
                                            </Style>
                                        </ListBox.ItemContainerStyle>
                                    </ListBox>
                                    <Button x:Name="btnAddWhitelist" Grid.Row="2" Style="{StaticResource SecondaryButton}"
                                            Content="Metti selezionato in whitelist" Height="28" Margin="0,8,0,0" HorizontalAlignment="Left" IsEnabled="False"/>
                                </Grid>
                            </Border>

                            <!-- COLONNA DESTRA: CAMBIAMENTI PER AREA -->
                            <Border Grid.Column="2" BorderBrush="#E2E7EE" BorderThickness="1" CornerRadius="6" Padding="10" Background="#FFFFFF">
                                <Grid>
                                    <Grid.RowDefinitions>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="*"/>
                                        <RowDefinition Height="Auto"/>
                                    </Grid.RowDefinitions>
                                    <TextBlock Grid.Row="0" Text="Cambiamenti per area" FontSize="13.5" FontWeight="Bold" Foreground="#1A2230" Margin="0,0,0,8"/>
                                    <DataGrid x:Name="dgAree" Grid.Row="1">
                                        <DataGrid.Columns>
                                            <DataGridTextColumn Header="Area" Binding="{Binding Area}" Width="*"/>
                                            <DataGridTextColumn Header="Nuovi" Binding="{Binding Nuovi}" Width="68"/>
                                            <DataGridTextColumn Header="Rimossi" Binding="{Binding Rimossi}" Width="72"/>
                                            <DataGridTextColumn Header="Modificati" Binding="{Binding Modificati}" Width="82"/>
                                        </DataGrid.Columns>
                                    </DataGrid>
                                    <TextBlock x:Name="lblNoteRiepilogo" Grid.Row="2" Text="" FontSize="12" Foreground="#5F6B7A" Margin="0,8,0,0" TextWrapping="Wrap"/>
                                </Grid>
                            </Border>
                        </Grid>

                        <!-- BARRA AZIONI POST-CONFRONTO -->
                        <Grid Grid.Row="2" Margin="0,10,0,0">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>

                            <StackPanel Grid.Column="0" Orientation="Horizontal">
                                <Button x:Name="btnResoconto" Style="{StaticResource SecondaryButton}" Content="Crea resoconto per AI" Height="34" Margin="0,0,8,0"/>
                                <Button x:Name="btnCopiaResoconto" Style="{StaticResource SecondaryButton}" Content="Copia resoconto per AI" Height="34" Margin="0,0,8,0" IsEnabled="False"/>
                                <Button x:Name="btnApriResoconto" Style="{StaticResource SecondaryButton}" Content="Apri resoconto.txt" Height="34" Margin="0,0,8,0" IsEnabled="False"/>
                                <Button x:Name="btnInviaIA" Style="{StaticResource PrimaryButton}" Content="Invia resoconto IA" Height="34" IsEnabled="False" ToolTip="Invia il resoconto a Gemini e mostra la risposta in una finestra"/>
                            </StackPanel>

                            <Button x:Name="btnVT" Grid.Column="1" Style="{StaticResource SecondaryButton}" Content="Verifica su VirusTotal" Height="34" IsEnabled="False"/>
                        </Grid>
                    </Grid>
                </TabItem>

                <!-- TAB 2: FOTOGRAFIE SALVATE -->
                <TabItem Header="Fotografie del sistema">
                    <Grid Margin="4,10,4,4">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <TextBlock Grid.Row="0" Text="Elenco delle istantanee salvate nella cartella 'fotografie'. Ogni foto e' una coppia .json (dati) + .md (leggibile). Per eliminarne piu' di una, tienile selezionate con Ctrl o Shift. Per rinominare l'etichetta seleziona una sola fotografia e premi 'Rinomina etichetta'."
                                   FontSize="12.5" Foreground="#5F6B7A" Margin="0,0,0,8" TextWrapping="Wrap"/>

                        <DataGrid x:Name="dgFoto" Grid.Row="1" SelectionMode="Extended">
                            <DataGrid.Columns>
                                <DataGridTextColumn Header="Data e ora" Binding="{Binding Generato}" Width="145"/>
                                <DataGridTextColumn Header="Etichetta" Binding="{Binding Etichetta}" Width="120"/>
                                <DataGridTextColumn Header="Admin" Binding="{Binding Admin}" Width="60"/>
                                <DataGridTextColumn Header="Dimensione" Binding="{Binding Dimensione}" Width="88"/>
                                <DataGridTextColumn Header="Contenuto acquisito" Binding="{Binding Contenuto}" Width="*"/>
                                <DataGridTextColumn Header="File JSON" Binding="{Binding NomeFile}" Width="240"/>
                            </DataGrid.Columns>
                        </DataGrid>

                        <StackPanel Grid.Row="2" Orientation="Horizontal" Margin="0,10,0,0">
                            <Button x:Name="btnAggiornaFoto" Style="{StaticResource SecondaryButton}" Content="Aggiorna elenco" Height="32" Margin="0,0,8,0"/>
                            <Button x:Name="btnRinominaEtichetta" Style="{StaticResource SecondaryButton}" Content="Rinomina etichetta" Height="32" Margin="0,0,8,0" IsEnabled="False"/>
                            <Button x:Name="btnApriFotoMd" Style="{StaticResource SecondaryButton}" Content="Apri riepilogo .md" Height="32" Margin="0,0,8,0"/>
                            <Button x:Name="btnEliminaFoto" Style="{StaticResource SecondaryButton}" Content="Elimina selezionate" Height="32" Margin="0,0,8,0" IsEnabled="False"/>
                            <Button x:Name="btnEliminaTutteFoto" Style="{StaticResource SecondaryButton}" Content="Elimina tutte" Height="32"/>
                        </StackPanel>
                    </Grid>
                </TabItem>

                <!-- TAB 3: DETTAGLI TECNICI E LOG -->
                <TabItem Header="Dettagli tecnici e log">
                    <Grid Margin="4,10,4,4">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                        </Grid.RowDefinitions>

                        <Grid Grid.Row="0" Margin="0,0,0,8">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="0" Text="Dettagli tecnici del confronto e registro operazioni in corso."
                                       FontSize="12.5" Foreground="#5F6B7A" VerticalAlignment="Center"/>
                            <Button x:Name="btnPulisciLog" Grid.Column="1" Style="{StaticResource SecondaryButton}" Content="Pulisci vista" Height="28"/>
                        </Grid>

                        <RichTextBox x:Name="txtOutput" Grid.Row="1" IsReadOnly="True" VerticalScrollBarVisibility="Auto"
                                     Background="#FAFBFD" BorderBrush="#E2E7EE" BorderThickness="1"
                                     FontFamily="Segoe UI" FontSize="12.5">
                            <FlowDocument PagePadding="10">
                                <FlowDocument.Resources>
                                    <Style TargetType="{x:Type Paragraph}">
                                        <Setter Property="Margin" Value="0,1,0,2"/>
                                    </Style>
                                </FlowDocument.Resources>
                            </FlowDocument>
                        </RichTextBox>
                    </Grid>
                </TabItem>

            </TabControl>
        </Border>

        <!-- RIGA 3: BARRA DI STATO -->
        <Grid Grid.Row="3" Margin="2,10,2,0">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="220"/>
            </Grid.ColumnDefinitions>
            <TextBlock x:Name="lblStato" Grid.Column="0" Text="Pronto" FontSize="12" Foreground="#5F6B7A" VerticalAlignment="Center"/>
            <ProgressBar x:Name="prgLavoro" Grid.Column="1" Height="10" Visibility="Collapsed" IsIndeterminate="True"/>
        </Grid>
    </Grid>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

# ------------------------------------------------------------
# RIFERIMENTI CONTROLLI E COLORI
# ------------------------------------------------------------

$lblCartella       = $window.FindName("lblCartella")
$bdAdmin           = $window.FindName("bdAdmin")
$lblAdmin          = $window.FindName("lblAdmin")
$lblConteggioFoto  = $window.FindName("lblConteggioFoto")
$btnWhitelist      = $window.FindName("btnWhitelist")
$btnApriCartella   = $window.FindName("btnApriCartella")
$txtEtichetta      = $window.FindName("txtEtichetta")
$btnFoto           = $window.FindName("btnFoto")
$cmbPrima          = $window.FindName("cmbPrima")
$cmbDopo           = $window.FindName("cmbDopo")
$btnConfronto      = $window.FindName("btnConfronto")
$tabsMain          = $window.FindName("tabsMain")
$bdVerdetto        = $window.FindName("bdVerdetto")
$txtVerdettoTitolo = $window.FindName("txtVerdettoTitolo")
$txtVerdettoSotto  = $window.FindName("txtVerdettoSotto")
$btnDettagli       = $window.FindName("btnDettagli")
$btnApriReport     = $window.FindName("btnApriReport")
$lstAttenzioni     = $window.FindName("lstAttenzioni")
$dgAree            = $window.FindName("dgAree")
$btnAddWhitelist   = $window.FindName("btnAddWhitelist")
$lblNoteRiepilogo  = $window.FindName("lblNoteRiepilogo")
$btnResoconto      = $window.FindName("btnResoconto")
$btnCopiaResoconto = $window.FindName("btnCopiaResoconto")
$btnApriResoconto  = $window.FindName("btnApriResoconto")
$btnInviaIA        = $window.FindName("btnInviaIA")
$btnVT             = $window.FindName("btnVT")
$dgFoto            = $window.FindName("dgFoto")
$btnAggiornaFoto   = $window.FindName("btnAggiornaFoto")
$btnRinominaEtichetta = $window.FindName("btnRinominaEtichetta")
$btnApriFotoMd     = $window.FindName("btnApriFotoMd")
$btnEliminaFoto    = $window.FindName("btnEliminaFoto")
$btnEliminaTutteFoto = $window.FindName("btnEliminaTutteFoto")
$btnPulisciLog     = $window.FindName("btnPulisciLog")
$txtOutput         = $window.FindName("txtOutput")
$lblStato          = $window.FindName("lblStato")
$prgLavoro         = $window.FindName("prgLavoro")

$brushConverter = New-Object System.Windows.Media.BrushConverter
function New-Brush {
    param([string]$Hex)
    return $brushConverter.ConvertFromString($Hex)
}

$C = @{
    Normale    = New-Brush "#1A2230"
    Tenue      = New-Brush "#5F6B7A"
    Verde      = New-Brush "#137333"
    VerdeBg    = New-Brush "#E6F4EA"
    VerdeBd    = New-Brush "#A8DAB5"
    Rosso      = New-Brush "#C5221F"
    RossoBg    = New-Brush "#FCE8E6"
    RossoBd    = New-Brush "#F6AEA9"
    Giallo     = New-Brush "#B06000"
    GialloBg   = New-Brush "#FEF7E0"
    GialloBd   = New-Brush "#FDE293"
    Blu        = New-Brush "#0F62FE"
    NeutroBg   = New-Brush "#F5F7FA"
    NeutroBd   = New-Brush "#DCE2EA"
    CodiceTesto  = New-Brush "#1F4E79"
    CodiceSfondo = New-Brush "#EEF3F8"
}

$lblCartella.Text = "Cartella: $scriptDir   |   solo lettura sul sistema"
if ($isAdmin) {
    $bdAdmin.Background = $C.VerdeBg
    $lblAdmin.Foreground = $C.Verde
    $lblAdmin.Text = "Amministratore: si"
} else {
    $bdAdmin.Background = $C.GialloBg
    $lblAdmin.Foreground = $C.Giallo
    $lblAdmin.Text = "Amministratore: no"
}

# ------------------------------------------------------------
# STATO APPLICAZIONE
# ------------------------------------------------------------

$script:job           = $null
$script:jobTitolo     = ""
$script:jobModo       = ""
$script:buffer        = New-Object System.Collections.ArrayList
$script:risultato     = $null
$script:dettagliOn    = $false
$script:vtDisponibile = Test-Path -LiteralPath $vtScript
$script:geminiDisponibile = Test-Path -LiteralPath $geminiScript
$script:resocontoDisponibile = Test-Path -LiteralPath (Join-Path $scriptDir "resoconto.txt")
$script:vtPossibile   = $false
$script:fotoLista     = @()
$script:ultimoPrima   = ""
$script:ultimoDopo    = ""
$whitelistPath        = Join-Path $scriptDir "whitelist.txt"

function Add-ToWhitelist {
    param([string]$Regola)
    $r = ([string]$Regola).Trim()
    if ($r -eq "") { return $false }
    if (-not (Test-Path -LiteralPath $whitelistPath)) {
        [System.IO.File]::WriteAllText($whitelistPath, "# Whitelist locale Stato Sistema`r`n", (New-Object System.Text.UTF8Encoding($false)))
    }
    $esistenti = @(Get-Content -LiteralPath $whitelistPath -Encoding UTF8 -ErrorAction SilentlyContinue | ForEach-Object { ([string]$_).Trim() })
    if ($esistenti -contains $r) { return $false }
    Add-Content -LiteralPath $whitelistPath -Value $r -Encoding UTF8
    return $true
}

function Get-WhitelistRuleFromText {
    param([string]$RawText)

    $t = ([string]$RawText).Trim()
    if ($t -eq "") { return "" }
    if ($t -match '\[([^\[\]]+[\\/][^\[\]]+)\]\s*$') {
        return $Matches[1].Trim()
    }
    if ($t -match '\b([A-Za-z0-9._-]+\.(exe|bat|cmd|ps1|msi))\b') {
        return $Matches[1].Trim()
    }
    return $t
}

function Invoke-WhitelistAttenzione {
    param([string]$RawText)

    if ($script:job) { return }
    $regola = Get-WhitelistRuleFromText -RawText $RawText
    if ([string]::IsNullOrWhiteSpace($regola)) { return }

    if (Add-ToWhitelist -Regola $regola) {
        $lblStato.Text = ("Aggiunto a whitelist: {0} - aggiornamento confronto..." -f $regola)
    } else {
        $lblStato.Text = ("Gia' presente in whitelist: {0} - aggiornamento confronto..." -f $regola)
    }

    if ($script:fotoLista.Count -ge 2) {
        Avvia-Confronto -Prima $script:ultimoPrima -Dopo $script:ultimoDopo
    }
}

function Show-WhitelistDialog {
    [xml]$wlXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Whitelist locale"
        Width="600" Height="460"
        MinWidth="480" MinHeight="360"
        WindowStartupLocation="CenterOwner"
        Background="#F3F5F8" FontFamily="Segoe UI" FontSize="13">
    <Grid Margin="14">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <TextBlock Grid.Row="0" Text="Programmi, percorsi o cartelle affidabili su questo computer" FontWeight="Bold" FontSize="14" Foreground="#1A2230"/>
        <TextBlock Grid.Row="1" Text="Esempi: MioTool.exe   |   C:\Cartella\app.exe   |   D:\Tools\   |   publisher:Nome Azienda"
                   FontSize="12" Foreground="#5F6B7A" Margin="0,3,0,10" TextWrapping="Wrap"/>
        <ListBox x:Name="lstWl" Grid.Row="2" BorderBrush="#DCE2EA" BorderThickness="1" Background="#FFFFFF" Margin="0,0,0,10"/>
        <Grid Grid.Row="3">
            <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <Grid Grid.Row="0" Margin="0,0,0,10">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBox x:Name="txtNuovaWl" Grid.Column="0" Height="32" Padding="8,4" Margin="0,0,8,0"/>
                <Button x:Name="btnAggWl" Grid.Column="1" Content="Aggiungi" Height="32" Padding="14,4" Margin="0,0,8,0"/>
                <Button x:Name="btnRimWl" Grid.Column="2" Content="Rimuovi selezionato" Height="32" Padding="12,4"/>
            </Grid>
            <StackPanel Grid.Row="1" Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="btnApriTxtWl" Content="Apri whitelist.txt" Height="32" Padding="12,4" Margin="0,0,8,0"/>
                <Button x:Name="btnChiudiWl" Content="Chiudi" Height="32" Padding="16,4"/>
            </StackPanel>
        </Grid>
    </Grid>
</Window>
'@
    $rd = New-Object System.Xml.XmlNodeReader $wlXaml
    $dlg = [Windows.Markup.XamlReader]::Load($rd)
    $dlg.Owner = $window
    $lstWl        = $dlg.FindName("lstWl")
    $txtNuovaWl   = $dlg.FindName("txtNuovaWl")
    $btnAggWl     = $dlg.FindName("btnAggWl")
    $btnRimWl     = $dlg.FindName("btnRimWl")
    $btnApriTxtWl = $dlg.FindName("btnApriTxtWl")
    $btnChiudiWl  = $dlg.FindName("btnChiudiWl")

    $caricaWl = {
        $lstWl.Items.Clear()
        if (Test-Path -LiteralPath $whitelistPath) {
            foreach ($l in @(Get-Content -LiteralPath $whitelistPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
                $t = ([string]$l).Trim()
                if ($t -eq "" -or $t.StartsWith("#")) { continue }
                [void]$lstWl.Items.Add($t)
            }
        }
    }
    & $caricaWl

    $btnAggWl.Add_Click({
        $v = $txtNuovaWl.Text.Trim()
        if ($v -ne "") {
            [void](Add-ToWhitelist -Regola $v)
            $txtNuovaWl.Clear()
            & $caricaWl
        }
    })
    $btnRimWl.Add_Click({
        $sel = $lstWl.SelectedItem
        if ($null -eq $sel -or -not (Test-Path -LiteralPath $whitelistPath)) { return }
        $nuove = New-Object System.Collections.ArrayList
        $rimosso = $false
        foreach ($l in @(Get-Content -LiteralPath $whitelistPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            if (-not $rimosso -and ([string]$l).Trim() -eq [string]$sel) { $rimosso = $true; continue }
            [void]$nuove.Add([string]$l)
        }
        [System.IO.File]::WriteAllLines($whitelistPath, [string[]]$nuove.ToArray([string]), (New-Object System.Text.UTF8Encoding($false)))
        & $caricaWl
    })
    $btnApriTxtWl.Add_Click({
        if (Test-Path -LiteralPath $whitelistPath) { Start-Process -FilePath $whitelistPath }
    })
    $btnChiudiWl.Add_Click({ $dlg.Close() })
    [void]$dlg.ShowDialog()
}

# ------------------------------------------------------------
# FUNZIONI (nomi esistenti preservati)
# ------------------------------------------------------------

function Clear-Output {
    $txtOutput.Document.Blocks.Clear()
}

function Add-Output {
    param(
        [string]$Text,
        $Color,
        [single]$Size = 0,
        $Stile = "Normal",
        [string]$Famiglia = "Segoe UI"
    )

    if ($null -eq $Color) { $Color = $C.Normale }
    if ($Color -is [System.Drawing.Color]) {
        $Color = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb($Color.A, $Color.R, $Color.G, $Color.B))
    }
    if ([string]::IsNullOrWhiteSpace($Text)) { $Text = "" }

    $p = New-Object System.Windows.Documents.Paragraph
    $p.Margin = New-Object System.Windows.Thickness(0, 1, 0, 2)
    $run = New-Object System.Windows.Documents.Run($Text.TrimEnd())
    $run.Foreground = $Color
    $run.FontFamily = New-Object System.Windows.Media.FontFamily($Famiglia)
    if ($Size -gt 0) {
        $run.FontSize = [double]($Size * 1.25)
    } else {
        $run.FontSize = 12.5
    }
    if ($Stile -eq "Bold" -or $Stile -eq [System.Drawing.FontStyle]::Bold) {
        $run.FontWeight = [System.Windows.FontWeights]::Bold
    }

    [void]$p.Inlines.Add($run)
    [void]$txtOutput.Document.Blocks.Add($p)
    $txtOutput.ScrollToEnd()
}

function Add-Riga {
    param($Item)

    $riga = [string]$Item
    if ([string]::IsNullOrWhiteSpace($riga)) { return }

    if ($riga -match 'ATTENZIONE|SOSPETTO') { Add-Output $riga $C.Rosso }
    elseif ($riga -match 'DA VERIFICARE') { Add-Output $riga $C.Giallo }
    elseif ($riga -match '\bmalicious\b') { Add-Output $riga $C.Rosso }
    elseif ($riga -match '\bsuspicious\b') { Add-Output $riga $C.Giallo }
    elseif ($riga -match '\bclean\b|\btrusted\b|vendor affidabile') { Add-Output $riga $C.Verde }
    elseif ($riga -match 'non trovato|Mai visto|SALTATO') { Add-Output $riga $C.Tenue }
    elseif ($riga -match 'salvat') { Add-Output $riga $C.Verde }
    elseif ($riga -match 'Connessioni esterne') { Add-Output $riga $C.Blu }
    elseif ($riga -match '^\[|^=+') { Add-Output $riga $C.Blu }
    else { Add-Output $riga $C.Normale }
}

function Carica-Fotografie {
    param([switch]$SelezionaUltimaDopo)
    $prevPrima = if ($cmbPrima.SelectedItem) { $cmbPrima.SelectedItem.NomeFile } else { "" }
    $prevDopo  = if ($cmbDopo.SelectedItem) { $cmbDopo.SelectedItem.NomeFile } else { "" }
    $inv = [System.Globalization.CultureInfo]::InvariantCulture

    $items = New-Object System.Collections.ArrayList
    if (Test-Path -LiteralPath $photoDir) {
        $files = @(Get-ChildItem -LiteralPath $photoDir -Filter "foto_*.json" -ErrorAction SilentlyContinue | Sort-Object Name)
        foreach ($f in $files) {
            $gen  = $f.LastWriteTime.ToString("dd/MM/yyyy HH:mm:ss", $inv)
            $eti  = "-"
            $adm  = "?"
            $cont = ""
            try {
                $raw = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($raw.generato) {
                    $dto = [datetimeoffset]::MinValue
                    if ([datetimeoffset]::TryParse([string]$raw.generato, $inv, [System.Globalization.DateTimeStyles]::None, [ref]$dto)) {
                        $gen = $dto.DateTime.ToString("dd/MM/yyyy HH:mm:ss", $inv)
                    } elseif ($f.Name -match '^foto_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})_') {
                        $gen = ("{0}/{1}/{2} {3}:{4}:{5}" -f $Matches[3], $Matches[2], $Matches[1], $Matches[4], $Matches[5], $Matches[6])
                    }
                }
                if ($raw.etichetta) { $eti = [string]$raw.etichetta }
                if ($null -ne $raw.amministratore) {
                    if ($raw.amministratore) { $adm = "si" } else { $adm = "no" }
                }
                if ($raw.sezioni) {
                    $s = $raw.sezioni
                    $cont = ("{0} processi, {1} conn., {2} porte, {3} servizi, {4} tracce" -f `
                        @($s.processi).Count, @($s.connessioni).Count, @($s.ascolto).Count, @($s.servizi).Count, @($s.tracce).Count)
                }
            } catch { }

            $kb = [Math]::Round($f.Length / 1KB, 0)
            $mdPath = [System.IO.Path]::ChangeExtension($f.FullName, ".md")
            $display = $gen
            if ($eti -and $eti -ne "-" -and $eti.ToLowerInvariant() -ne "istantanea") {
                $display = ("{0} - {1}" -f $gen, $eti)
            }
            [void]$items.Add([PSCustomObject]@{
                NomeFile   = $f.Name
                FullPath   = $f.FullName
                MdPath     = $mdPath
                Generato   = $gen
                Etichetta  = $eti
                Admin      = $adm
                Dimensione = ("{0:N0} KB" -f $kb)
                Contenuto  = $cont
                Display    = $display
            })
        }
    }

    $script:fotoLista = @($items)
    $dgFoto.ItemsSource = $script:fotoLista
    $cmbPrima.ItemsSource = $script:fotoLista
    $cmbDopo.ItemsSource  = $script:fotoLista

    $n = $script:fotoLista.Count
    if ($n -eq 1) { $lblConteggioFoto.Text = "1 fotografia" }
    else { $lblConteggioFoto.Text = "$n fotografie" }

    if ($n -ge 1) {
        $idxPrima = 0
        $idxDopo  = $n - 1
        if ($prevPrima) {
            for ($i = 0; $i -lt $n; $i++) {
                if ($script:fotoLista[$i].NomeFile -eq $prevPrima) { $idxPrima = $i; break }
            }
        }
        if (-not $SelezionaUltimaDopo -and $prevDopo) {
            for ($i = 0; $i -lt $n; $i++) {
                if ($script:fotoLista[$i].NomeFile -eq $prevDopo) { $idxDopo = $i; break }
            }
        }
        $cmbPrima.SelectedIndex = $idxPrima
        $cmbDopo.SelectedIndex  = $idxDopo
    }

    $btnConfronto.IsEnabled = ($n -ge 2) -and ($null -eq $script:job)
    $btnEliminaFoto.IsEnabled = $false
    $btnRinominaEtichetta.IsEnabled = $false
    $btnEliminaTutteFoto.IsEnabled = ($n -ge 1) -and ($null -eq $script:job)
}

function Reset-Confronto {
    $script:risultato = $null
    $script:dettagliOn = $false
    $script:vtPossibile = $false
    $script:ultimoPrima = ""
    $script:ultimoDopo = ""
    $btnVT.IsEnabled = $false
    $btnDettagli.Content = "Mostra dettagli tecnici"
    $btnDettagli.IsEnabled = $false
    $btnApriReport.IsEnabled = $false
    $bdVerdetto.Background = $C.NeutroBg
    $bdVerdetto.BorderBrush = $C.NeutroBd
    $txtVerdettoTitolo.Foreground = $C.Normale
    $txtVerdettoTitolo.Text = "Pronto per il confronto"
    if ($script:fotoLista.Count -lt 2) {
        $txtVerdettoSotto.Text = "Scatta almeno due fotografie (prima e dopo una operazione) per poterle confrontare."
    } else {
        $txtVerdettoSotto.Text = "Premi 'Confronta' per analizzare le differenze tra due fotografie."
    }
    $lstAttenzioni.Items.Clear()
    $dgAree.ItemsSource = $null
    $lblNoteRiepilogo.Text = ""
    $btnAddWhitelist.IsEnabled = $false
}

function Invoke-EliminaFotografie {
    param([object[]]$Foto)

    if ($script:job) {
        Add-Output "Attendere: e' in corso '$($script:jobTitolo)'." $C.Giallo
        return
    }

    $lista = @($Foto | Where-Object { $null -ne $_ })
    if ($lista.Count -eq 0) { return }

    $nomi = @($lista | ForEach-Object { [string]$_.NomeFile })
    $anteprima = ($nomi | Select-Object -First 10) -join "`r`n"
    if ($nomi.Count -gt 10) { $anteprima += ("`r`n... e altre {0}" -f ($nomi.Count - 10)) }
    $parola = "fotografie"
    if ($nomi.Count -eq 1) { $parola = "fotografia" }
    $domanda = ("Eliminare {0} {1}?`r`n`r`n{2}`r`n`r`nVengono cancellati i file .json e .md. L'operazione non si puo' annullare." -f $nomi.Count, $parola, $anteprima)
    $risp = [System.Windows.MessageBox]::Show($domanda, "Elimina fotografie", [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning, [System.Windows.MessageBoxResult]::No)
    if ($risp -ne [System.Windows.MessageBoxResult]::Yes) { return }

    $dirFull = [System.IO.Path]::GetFullPath($photoDir).TrimEnd("\") + "\"
    $eliminate = 0
    $eliminatiNomi = @()
    $errori = @()
    foreach ($f in $lista) {
        $ok = $true
        try {
            foreach ($p in @([string]$f.FullPath, [string]$f.MdPath)) {
                if ([string]::IsNullOrWhiteSpace($p)) { continue }
                if (-not (Test-Path -LiteralPath $p)) { continue }
                $full = [System.IO.Path]::GetFullPath($p)
                if (-not $full.StartsWith($dirFull, [System.StringComparison]::OrdinalIgnoreCase)) { throw "percorso fuori dalla cartella fotografie" }
                Remove-Item -LiteralPath $full -Force -ErrorAction Stop
            }
        } catch {
            $ok = $false
            $errori += ("{0}: {1}" -f $f.NomeFile, $_.Exception.Message)
        }
        if ($ok) {
            $eliminate++
            $eliminatiNomi += [string]$f.NomeFile
        }
    }

    $ultimoCoinvolto = $false
    foreach ($nome in $eliminatiNomi) {
        if ($nome -eq $script:ultimoPrima -or $nome -eq $script:ultimoDopo) { $ultimoCoinvolto = $true; break }
    }

    Carica-Fotografie
    if ($ultimoCoinvolto -and $null -ne $script:risultato) { Reset-Confronto }

    if ($eliminate -gt 0) {
        Add-Output ("Eliminate {0} fotografie dalla cartella fotografie." -f $eliminate) $C.Verde
        $lblStato.Text = ("Eliminate {0} fotografie." -f $eliminate)
    }
    if ($errori.Count -gt 0) {
        foreach ($e in $errori) { Add-Output ("Non eliminata: " + $e) $C.Rosso }
        $lblStato.Text = "Alcune fotografie non sono state eliminate."
        [void][System.Windows.MessageBox]::Show(("Non e' stato possibile eliminare:`r`n" + ($errori -join "`r`n")), "Elimina fotografie", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning)
    }
}

function Invoke-RinominaEtichetta {
    if ($script:job) { return }

    $sel = $dgFoto.SelectedItem
    if ($null -eq $sel) { return }

    [xml]$rx = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Rinomina etichetta"
        Width="440" Height="210"
        ResizeMode="NoResize"
        WindowStartupLocation="CenterOwner"
        Background="#F3F5F8" FontFamily="Segoe UI" FontSize="13">
    <Grid Margin="14">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <TextBlock Grid.Row="0" Text="Nuova etichetta per la fotografia selezionata" FontWeight="Bold" FontSize="14" Foreground="#1A2230"/>
        <TextBlock Grid.Row="1" Text="Lascia 'istantanea' per l'etichetta predefinita." FontSize="12" Foreground="#5F6B7A" Margin="0,8,0,0"/>
        <TextBox x:Name="txtNuovaEtichetta" Grid.Row="2" Height="32" VerticalAlignment="Center"/>
        <StackPanel Grid.Row="3" Orientation="Horizontal" HorizontalAlignment="Right">
            <Button x:Name="btnOkEtichetta" Content="Salva" Height="32" Padding="16,4" Margin="0,0,8,0" IsDefault="True"/>
            <Button x:Name="btnAnnullaEtichetta" Content="Annulla" Height="32" Padding="16,4" IsCancel="True"/>
        </StackPanel>
    </Grid>
</Window>
'@
    $rd = New-Object System.Xml.XmlNodeReader $rx
    $dlg = [Windows.Markup.XamlReader]::Load($rd)
    $dlg.Owner = $window
    $txtNuovaEtichetta  = $dlg.FindName("txtNuovaEtichetta")
    $btnOkEtichetta     = $dlg.FindName("btnOkEtichetta")
    $btnAnnullaEtichetta = $dlg.FindName("btnAnnullaEtichetta")

    $etiAttuale = [string]$sel.Etichetta
    if ([string]::IsNullOrWhiteSpace($etiAttuale) -or $etiAttuale -eq "-") { $etiAttuale = "istantanea" }
    $txtNuovaEtichetta.Text = $etiAttuale

    $btnOkEtichetta.Add_Click({ $dlg.DialogResult = $true })
    $btnAnnullaEtichetta.Add_Click({ $dlg.DialogResult = $false })

    $ok = $dlg.ShowDialog()
    if ($ok -ne $true) { return }

    $nuova = ([string]$txtNuovaEtichetta.Text) -replace '[\r\n]+', ' '
    $nuova = $nuova.Trim()
    if ($nuova -eq "") { $nuova = "istantanea" }
    if ($nuova.Length -gt 60) { $nuova = $nuova.Substring(0, 60).Trim() }

    $jsonPath = [string]$sel.FullPath
    $mdPath   = [string]$sel.MdPath
    $dirFull  = [System.IO.Path]::GetFullPath($photoDir).TrimEnd("\") + "\"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)

    try {
        $fullJson = [System.IO.Path]::GetFullPath($jsonPath)
        if (-not $fullJson.StartsWith($dirFull, [System.StringComparison]::OrdinalIgnoreCase)) { throw "percorso fuori dalla cartella fotografie" }
        if (-not (Test-Path -LiteralPath $fullJson)) { throw "file JSON non trovato" }

        $raw = [System.IO.File]::ReadAllText($fullJson, [System.Text.Encoding]::UTF8)
        $valoreJson = (ConvertTo-Json -InputObject $nuova).Trim()
        if ($valoreJson.Length -ge 2) { $valoreJson = $valoreJson.Substring(1, $valoreJson.Length - 2) }
        $rxJson = '("etichetta"\s*:\s*)"(?:[^"\\]|\\.)*"'
        if (-not [regex]::IsMatch($raw, $rxJson)) { throw "campo etichetta non trovato nel JSON" }
        $raw2 = [regex]::Replace($raw, $rxJson, { param($m) $m.Groups[1].Value + '"' + $valoreJson + '"' })
        $check = $raw2 | ConvertFrom-Json
        if ([string]$check.etichetta -ne $nuova) { throw "verifica del JSON non riuscita" }
        [System.IO.File]::WriteAllText($fullJson, $raw2, $utf8NoBom)

        $mdFull = [System.IO.Path]::GetFullPath($mdPath)
        if ($mdFull.StartsWith($dirFull, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $mdFull)) {
            $mdRaw = [System.IO.File]::ReadAllText($mdFull, [System.Text.Encoding]::UTF8)
            $md2 = [regex]::Replace($mdRaw, '(?m)^(- \*\*Etichetta\*\*:[ \t]*)[^\r\n]*', { param($m) $m.Groups[1].Value + $nuova })
            [System.IO.File]::WriteAllText($mdFull, $md2, $utf8NoBom)
        }
    } catch {
        Add-Output ("Rinomina non riuscita: " + $_.Exception.Message) $C.Rosso
        [void][System.Windows.MessageBox]::Show(("Non e' stato possibile rinominare l'etichetta:`r`n" + $_.Exception.Message), "Rinomina etichetta", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Warning)
        return
    }

    $nomeFile = [string]$sel.NomeFile
    Carica-Fotografie
    foreach ($it in $script:fotoLista) {
        if ($it.NomeFile -eq $nomeFile) { $dgFoto.SelectedItem = $it; break }
    }
    Add-Output ("Etichetta aggiornata in '{0}' per {1}." -f $nuova, $nomeFile) $C.Verde
    $lblStato.Text = ("Etichetta aggiornata: {0}" -f $nuova)
}

function Set-Occupato {
    param([bool]$Occupato)

    $nFoto = $script:fotoLista.Count
    $btnFoto.IsEnabled          = -not $Occupato
    $btnConfronto.IsEnabled     = (-not $Occupato) -and ($nFoto -ge 2)
    $cmbPrima.IsEnabled         = -not $Occupato
    $cmbDopo.IsEnabled          = -not $Occupato
    $btnResoconto.IsEnabled     = -not $Occupato
    $haReportIA = ($null -ne $script:risultato -and $script:risultato.Report) -or (@(Get-ChildItem -LiteralPath $photoDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue).Count -gt 0)
    $btnInviaIA.IsEnabled       = (-not $Occupato) -and ($script:resocontoDisponibile -or $haReportIA) -and $script:geminiDisponibile
    $btnVT.IsEnabled            = (-not $Occupato) -and $script:vtDisponibile -and $script:vtPossibile
    $txtEtichetta.IsEnabled     = -not $Occupato
    $nSelFoto = @($dgFoto.SelectedItems).Count
    $btnEliminaFoto.IsEnabled      = (-not $Occupato) -and ($nSelFoto -ge 1)
    $btnRinominaEtichetta.IsEnabled = (-not $Occupato) -and ($nSelFoto -eq 1)
    $btnEliminaTutteFoto.IsEnabled = (-not $Occupato) -and ($nFoto -ge 1)

    if ($Occupato) {
        $window.Cursor = [System.Windows.Input.Cursors]::Wait
        $prgLavoro.Visibility = [System.Windows.Visibility]::Visible
        $btnDettagli.IsEnabled = $false
        $btnApriReport.IsEnabled = $false
        $lstAttenzioni.IsEnabled = $false
        $btnAddWhitelist.IsEnabled = $false
    } else {
        $window.Cursor = [System.Windows.Input.Cursors]::Arrow
        $prgLavoro.Visibility = [System.Windows.Visibility]::Collapsed
        $btnDettagli.IsEnabled = ($null -ne $script:risultato)
        $btnApriReport.IsEnabled = ($null -ne $script:risultato -and -not [string]::IsNullOrWhiteSpace($script:risultato.Report))
        $lstAttenzioni.IsEnabled = $true
        $selAtt = $lstAttenzioni.SelectedItem
        $btnAddWhitelist.IsEnabled = ($null -ne $selAtt -and -not [string]::IsNullOrWhiteSpace([string]$selAtt.Tag))
    }
}

function Avvia-Job {
    param([string]$Titolo, [string]$Modo, [scriptblock]$Blocco, [object[]]$Argomenti)

    if ($script:job) {
        Add-Output "Attendere: e' in corso '$($script:jobTitolo)'." $C.Giallo
        return
    }

    $script:jobTitolo = $Titolo
    $script:jobModo = $Modo
    $script:buffer = New-Object System.Collections.ArrayList
    $script:job = Start-Job -ScriptBlock $Blocco -ArgumentList $Argomenti
    Set-Occupato $true
    $lblStato.Text = "In corso: $Titolo"
    $script:timer.Start()
}

function Avvia-Fotografia {
    if ($script:job) { return }

    $etichetta = $txtEtichetta.Text.Trim()
    if ($etichetta -eq "") { $etichetta = "istantanea" }

    Clear-Output
    Add-Output "FOTOGRAFIA DI SISTEMA" $C.Blu 13 "Bold"
    Add-Output "Etichetta: $etichetta" $C.Tenue
    Add-Output ""
    $tabsMain.SelectedIndex = 2

    Avvia-Job -Titolo "fotografia in corso" -Modo "foto" -Blocco {
        param($script, $nome)
        & $script -Azione "fotografa" -Nome $nome 6>&1 2>&1
    } -Argomenti @($statoScript, $etichetta)
}

function Avvia-Confronto {
    param(
        [string]$Prima = "",
        [string]$Dopo = ""
    )

    if ($script:job) { return }

    $usaSelezione = (-not [string]::IsNullOrWhiteSpace($Prima) -and -not [string]::IsNullOrWhiteSpace($Dopo))
    if ($usaSelezione -and ($Prima -eq $Dopo)) {
        [void][System.Windows.MessageBox]::Show(
            "Hai selezionato la stessa fotografia per Prima e Dopo. Scegli due istantanee diverse.",
            "Confronto fotografie",
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Information
        )
        return
    }

    Clear-Output
    Add-Output "CONFRONTO FOTOGRAFIE" $C.Blu 13 "Bold"
    if ($usaSelezione) {
        $script:ultimoPrima = $Prima
        $script:ultimoDopo  = $Dopo
        Add-Output ("Prima: {0}" -f $Prima) $C.Tenue
        Add-Output ("Dopo : {0}" -f $Dopo) $C.Tenue
    } else {
        $script:ultimoPrima = ""
        $script:ultimoDopo  = ""
        Add-Output "Confronto automatico: piu' vecchia -> piu' recente" $C.Tenue
    }

    $script:risultato = $null
    $script:dettagliOn = $false
    $script:vtPossibile = $false
    $btnVT.IsEnabled = $false
    $btnDettagli.Content = "Mostra dettagli tecnici"
    $btnDettagli.IsEnabled = $false
    $btnApriReport.IsEnabled = $false

    $bdVerdetto.Background = $C.NeutroBg
    $bdVerdetto.BorderBrush = $C.NeutroBd
    $txtVerdettoTitolo.Foreground = $C.Normale
    $txtVerdettoTitolo.Text = "Analisi in corso..."
    $txtVerdettoSotto.Text = "Lettura delle due fotografie e calcolo delle differenze."
    $lstAttenzioni.Items.Clear()
    $dgAree.ItemsSource = $null
    $lblNoteRiepilogo.Text = ""
    $tabsMain.SelectedIndex = 0

    if ($usaSelezione) {
        Avvia-Job -Titolo "confronto selezionate in corso" -Modo "confronto" -Blocco {
            param($stato, $spiega, $pDir, $p, $d)
            $esistenti = @(Get-ChildItem -LiteralPath $pDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
            & $stato -Azione "confronta" -Prima $p -Dopo $d | Out-Null
            $nuovi = @(Get-ChildItem -LiteralPath $pDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue |
                Where-Object { $esistenti -notcontains $_.Name } |
                Sort-Object LastWriteTime -Descending)
            if ($nuovi.Count -eq 0) {
                $nuovi = @(Get-ChildItem -LiteralPath $pDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue |
                    Sort-Object LastWriteTime -Descending)
            }
            if ($nuovi.Count -gt 0) {
                & $spiega -File $nuovi[0].FullName -Automatico -Riepilogo -Dettagli 6>&1 2>&1
            } else {
                Write-Output "#VERDETTO|attenzione|Confronto non riuscito"
                Write-Output "#MESSAGGIO|Impossibile generare il report per le fotografie scelte."
            }
        } -Argomenti @($statoScript, $spiegaScript, $photoDir, $Prima, $Dopo)
    } else {
        Avvia-Job -Titolo "confronto in corso" -Modo "confronto" -Blocco {
            param($script)
            & $script -Automatico -Riepilogo -Dettagli 6>&1 2>&1
        } -Argomenti @($spiegaScript)
    }
}

function Avvia-Resoconto {
    if ($script:job) { return }

    $report = ""
    if ($null -ne $script:risultato -and $script:risultato.Report) { $report = $script:risultato.Report }

    try {
        $esito = @(& $resocontoScript -Report $report 6>&1 2>&1)
        foreach ($riga in $esito) {
            $testo = ([string]$riga).Trim()
            if ($testo -eq "") { continue }
            Add-Output $testo $C.Verde
        }
        $resPath = Join-Path $scriptDir "resoconto.txt"
        $okRes = Test-Path -LiteralPath $resPath
        $script:resocontoDisponibile = $okRes
        $btnCopiaResoconto.IsEnabled = $okRes
        $btnApriResoconto.IsEnabled  = $okRes
        $btnInviaIA.IsEnabled = $okRes -and (-not $script:job) -and $script:geminiDisponibile
        $lblStato.Text = "Resoconto AI creato: resoconto.txt (puoi copiarlo, aprirlo o inviarlo)"
    } catch {
        Add-Output ("Non riesco a creare il resoconto: " + $_.Exception.Message) $C.Rosso
        $lblStato.Text = "Errore nella creazione del resoconto"
    }
}

function Leggi-RispostaIA {
    param([object[]]$Righe)

    $r = @{
        Errore  = ""
        Testo   = ""
        Modello = ""
        Data    = ""
        Note    = @()
    }
    foreach ($riga in $Righe) {
        $t = ([string]$riga).Trim()
        if ($t.StartsWith("#IA-ERRORE|")) { $r.Errore = $t.Substring(11); continue }
        if ($t.StartsWith("#IA-META|")) {
            $p = $t.Split("|")
            if ($p.Count -ge 2) { $r.Modello = $p[1] }
            if ($p.Count -ge 3) { $r.Data = $p[2] }
            continue
        }
        if ($t.StartsWith("#IA-NOTA|")) { $r.Note += $t.Substring(9); continue }
        if ($t.StartsWith("#IA-TESTO|")) {
            try { $r.Testo = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($t.Substring(10))) } catch { }
            continue
        }
    }
    return $r
}

function Avvia-InvioIA {
    if ($script:job) { return }
    if (-not $script:geminiDisponibile) {
        Add-Output "File invia-gemini.ps1 non trovato nella cartella del progetto." $C.Rosso
        return
    }
    $haReportIA = ($null -ne $script:risultato -and $script:risultato.Report) -or (@(Get-ChildItem -LiteralPath $photoDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue).Count -gt 0)
    if ($haReportIA -and (Test-Path -LiteralPath $resocontoScript)) {
        Add-Output "Aggiorno automaticamente resoconto.txt dall'ultimo confronto..." $C.Tenue
        Avvia-Resoconto
    }

    $resPath = Join-Path $scriptDir "resoconto.txt"
    if (-not (Test-Path -LiteralPath $resPath)) {
        Add-Output "Nessun confronto disponibile: esegui prima un confronto oppure premi 'Crea resoconto per AI'." $C.Tenue
        return
    }
    Add-Output ""
    Add-Output "INVIO RESOCONTO A GEMINI" $C.Blu 13 "Bold"
    Add-Output "Invio di resoconto.txt a Gemini. La risposta apparira' in una finestra." $C.Tenue

    Avvia-Job -Titolo "invio del resoconto a Gemini" -Modo "ia" -Blocco {
        param($script, $res)
        & $script -Resoconto $res 6>&1 2>&1
    } -Argomenti @($geminiScript, $resPath)
}

function Add-InlineIA {
    param(
        $Paragrafo,
        [string]$Testo,
        [double]$Dimensione = 13.5,
        $Colore,
        [string]$Famiglia = "Segoe UI",
        [bool]$Grassetto = $false,
        [bool]$Corsivo = $false
    )
    if ($null -eq $Colore) { $Colore = $C.Normale }
    if ([string]::IsNullOrEmpty($Testo)) { return }

    $rx = '(\*\*[^*\r\n]+\*\*|`[^`\r\n]+`|\*[^*\r\n]+\*)'
    foreach ($pezzo in [regex]::Split($Testo, $rx)) {
        if ($pezzo -eq "") { continue }
        $t = $pezzo
        $bold = $Grassetto
        $ital = $Corsivo
        $fam = $Famiglia
        $col = $Colore
        $sfondo = $null
        if ($t.Length -ge 4 -and $t.StartsWith("**") -and $t.EndsWith("**")) {
            $t = $t.Substring(2, $t.Length - 4)
            $bold = $true
        } elseif ($t.Length -ge 2 -and $t.StartsWith('`') -and $t.EndsWith('`')) {
            $t = $t.Substring(1, $t.Length - 2)
            $fam = "Consolas"
            $col = $C.CodiceTesto
            $sfondo = $C.CodiceSfondo
        } elseif ($t.Length -ge 2 -and $t.StartsWith("*") -and $t.EndsWith("*")) {
            $t = $t.Substring(1, $t.Length - 2)
            $ital = $true
        }
        if ($t -eq "") { continue }
        $run = New-Object System.Windows.Documents.Run($t)
        $run.FontSize = $Dimensione
        $run.Foreground = $col
        $run.FontFamily = New-Object System.Windows.Media.FontFamily($fam)
        if ($bold) { $run.FontWeight = [System.Windows.FontWeights]::SemiBold }
        if ($ital) { $run.FontStyle = [System.Windows.FontStyles]::Italic }
        if ($null -ne $sfondo) { $run.Background = $sfondo }
        [void]$Paragrafo.Inlines.Add($run)
    }
}

function Set-TestoRispostaIA {
    param($Documento, [string]$Testo, $ColoreBase)

    $Documento.Blocks.Clear()
    if ($null -eq $ColoreBase) { $ColoreBase = $C.Normale }
    if ([string]::IsNullOrWhiteSpace($Testo)) { return }

    $norm = $Testo -replace "`r`n", "`n"
    $norm = $norm -replace "`r", "`n"
    $inCodice = $false

    foreach ($rigaGrezza in ($norm -split "`n")) {
        $riga = $rigaGrezza.TrimEnd()
        $pulita = $riga.Trim()

        if ($pulita.StartsWith('```')) {
            $inCodice = -not $inCodice
            continue
        }

        $p = New-Object System.Windows.Documents.Paragraph

        if ($inCodice) {
            $p.Margin = New-Object System.Windows.Thickness(12, 0, 0, 1)
            $run = New-Object System.Windows.Documents.Run($riga)
            $run.FontFamily = New-Object System.Windows.Media.FontFamily("Consolas")
            $run.FontSize = 12
            $run.Foreground = $C.CodiceTesto
            [void]$p.Inlines.Add($run)
            [void]$Documento.Blocks.Add($p)
            continue
        }

        if ($pulita -eq "") {
            $p.Margin = New-Object System.Windows.Thickness(0, 0, 0, 0)
            $run = New-Object System.Windows.Documents.Run("")
            $run.FontSize = 6
            [void]$p.Inlines.Add($run)
            [void]$Documento.Blocks.Add($p)
            continue
        }

        if ($pulita -match '^([-*_])(\s*\1){2,}$') { continue }

        if ($pulita -match '^(#{1,6})\s+(.+?)\s*#*$') {
            $livello = $Matches[1].Length
            $titolo = $Matches[2]
            $dim = 14.5
            $col = $ColoreBase
            if ($livello -eq 1) { $dim = 19; $col = $C.Blu }
            elseif ($livello -eq 2) { $dim = 16.5; $col = $C.Blu }
            $p.Margin = New-Object System.Windows.Thickness(0, 12, 0, 4)
            Add-InlineIA -Paragrafo $p -Testo $titolo -Dimensione $dim -Colore $col -Grassetto $true
            [void]$Documento.Blocks.Add($p)
            continue
        }

        if ($pulita -match '^[-*+]\s+(.+)$') {
            $p.Margin = New-Object System.Windows.Thickness(16, 1, 0, 4)
            $p.LineHeight = 19
            $punto = New-Object System.Windows.Documents.Run("-  ")
            $punto.FontSize = 13.5
            $punto.Foreground = $C.Blu
            $punto.FontWeight = [System.Windows.FontWeights]::SemiBold
            [void]$p.Inlines.Add($punto)
            Add-InlineIA -Paragrafo $p -Testo $Matches[1] -Dimensione 13.5 -Colore $ColoreBase
            [void]$Documento.Blocks.Add($p)
            continue
        }

        if ($pulita -match '^(\d+)[.)]\s+(.+)$') {
            $p.Margin = New-Object System.Windows.Thickness(16, 1, 0, 4)
            $p.LineHeight = 19
            $num = New-Object System.Windows.Documents.Run($Matches[1] + ".  ")
            $num.FontSize = 13.5
            $num.Foreground = $C.Blu
            $num.FontWeight = [System.Windows.FontWeights]::SemiBold
            [void]$p.Inlines.Add($num)
            Add-InlineIA -Paragrafo $p -Testo $Matches[2] -Dimensione 13.5 -Colore $ColoreBase
            [void]$Documento.Blocks.Add($p)
            continue
        }

        if ($pulita -match '^>\s?(.*)$') {
            $p.Margin = New-Object System.Windows.Thickness(16, 1, 0, 4)
            Add-InlineIA -Paragrafo $p -Testo $pulita.Substring(1).Trim() -Dimensione 13 -Colore $C.Tenue -Corsivo $true
            [void]$Documento.Blocks.Add($p)
            continue
        }

        $p.Margin = New-Object System.Windows.Thickness(0, 2, 0, 5)
        $p.LineHeight = 19.5
        Add-InlineIA -Paragrafo $p -Testo $pulita -Dimensione 13.5 -Colore $ColoreBase
        [void]$Documento.Blocks.Add($p)
    }
}

function Show-RispostaIA {
    param(
        [string]$Testo = "",
        [string]$Errore = "",
        [string]$Modello = "",
        [string]$Data = "",
        [object[]]$Note = @()
    )

    [xml]$ix = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Risposta IA - Gemini"
        Width="920" Height="700"
        MinWidth="680" MinHeight="480"
        WindowStartupLocation="CenterOwner"
        ShowInTaskbar="False"
        Background="#F3F5F8" FontFamily="Segoe UI" FontSize="13"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
    <Window.Resources>
        <Style x:Key="IaPrimary" TargetType="Button">
            <Setter Property="Background" Value="#0F62FE"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="14,7"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#0353E9"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#003EB8"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="IaSecondary" TargetType="Button">
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="Foreground" Value="#1A2230"/>
            <Setter Property="BorderBrush" Value="#CBD3DE"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="12,6"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#EFF3F8"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#E2E8F0"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>
    <Grid Margin="14">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <Border Grid.Row="0" Background="#FFFFFF" BorderBrush="#DCE2EA" BorderThickness="1" CornerRadius="8" Padding="14,12" Margin="0,0,0,12">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0" VerticalAlignment="Center">
                    <TextBlock x:Name="lblIaTitolo" Text="Risposta dell'IA" FontSize="18" FontWeight="Bold" Foreground="#1A2230"/>
                    <TextBlock x:Name="lblIaSotto" Text="" FontSize="12.5" Foreground="#5F6B7A" Margin="0,3,0,0" TextWrapping="Wrap"/>
                </StackPanel>
                <Border x:Name="bdIaBadge" Grid.Column="1" CornerRadius="12" Padding="12,5" Margin="12,0,0,0" Background="#E8F0FE" VerticalAlignment="Center">
                    <TextBlock x:Name="lblIaBadge" Text="Gemini" FontSize="12" FontWeight="SemiBold" Foreground="#0F62FE"/>
                </Border>
            </Grid>
        </Border>

        <Border Grid.Row="1" Background="#FFFFFF" BorderBrush="#DCE2EA" BorderThickness="1" CornerRadius="8" Padding="6">
            <RichTextBox x:Name="txtIaRisposta" IsReadOnly="True" BorderThickness="0" Background="#FFFFFF"
                         VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"
                         FontFamily="Segoe UI" FontSize="13.5" Foreground="#1A2230"
                         Padding="10" SelectionBrush="#BBD3FF">
                <FlowDocument PagePadding="0">
                    <FlowDocument.Resources>
                        <Style TargetType="{x:Type Paragraph}">
                            <Setter Property="Margin" Value="0,2,0,5"/>
                        </Style>
                    </FlowDocument.Resources>
                </FlowDocument>
            </RichTextBox>
        </Border>

        <Grid Grid.Row="2" Margin="0,10,0,0">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <TextBlock x:Name="lblIaHint" Grid.Column="0" Text="" FontSize="11.5" Foreground="#5F6B7A" TextWrapping="Wrap" VerticalAlignment="Center" Margin="2,0,12,0"/>
            <StackPanel Grid.Column="1" Orientation="Horizontal">
                <Button x:Name="btnIaCopia" Style="{StaticResource IaSecondary}" Content="Copia risposta" Height="34" Margin="0,0,8,0"/>
                <Button x:Name="btnIaSalva" Style="{StaticResource IaSecondary}" Content="Salva come .txt" Height="34" Margin="0,0,8,0"/>
                <Button x:Name="btnIaChiudi" Style="{StaticResource IaPrimary}" Content="Chiudi" Height="34" Padding="18,7" IsCancel="True"/>
            </StackPanel>
        </Grid>
    </Grid>
</Window>
'@
    $rd = New-Object System.Xml.XmlNodeReader $ix
    $dlg = [Windows.Markup.XamlReader]::Load($rd)
    $dlg.Owner = $window

    $lblIaTitolo   = $dlg.FindName("lblIaTitolo")
    $lblIaSotto    = $dlg.FindName("lblIaSotto")
    $bdIaBadge     = $dlg.FindName("bdIaBadge")
    $lblIaBadge    = $dlg.FindName("lblIaBadge")
    $txtIaRisposta = $dlg.FindName("txtIaRisposta")
    $lblIaHint     = $dlg.FindName("lblIaHint")
    $btnIaCopia    = $dlg.FindName("btnIaCopia")
    $btnIaSalva    = $dlg.FindName("btnIaSalva")
    $btnIaChiudi   = $dlg.FindName("btnIaChiudi")

    $modelloLoc = [string]$Modello
    $dataLoc = [string]$Data
    $testoLoc = [string]$Testo
    $noteLoc = @($Note)

    if (-not [string]::IsNullOrWhiteSpace($Errore)) {
        $bdIaBadge.Background = $C.RossoBg
        $lblIaBadge.Foreground = $C.Rosso
        $lblIaBadge.Text = "Invio non riuscito"
        $lblIaTitolo.Text = "Invio non riuscito"
        $lblIaSotto.Text = "Il resoconto non e' stato inviato a Gemini. Il messaggio qui sotto spiega il motivo."

        $doc = $txtIaRisposta.Document
        $doc.Blocks.Clear()
        $p = New-Object System.Windows.Documents.Paragraph
        $p.Margin = New-Object System.Windows.Thickness(4, 6, 4, 4)
        $p.LineHeight = 20
        $run = New-Object System.Windows.Documents.Run([string]$Errore)
        $run.Foreground = $C.Rosso
        $run.FontSize = 13.5
        [void]$p.Inlines.Add($run)
        [void]$doc.Blocks.Add($p)

        $lblIaHint.Text = "Puoi riprovare dal pulsante 'Invia resoconto IA'. Il file resoconto.txt non viene modificato."
        $lblIaHint.Foreground = $C.Tenue
        $btnIaCopia.Visibility = [System.Windows.Visibility]::Collapsed
        $btnIaSalva.Visibility = [System.Windows.Visibility]::Collapsed
        $txtIaRisposta.ScrollToHome()
    } else {
        $sotto = "Risposta generata da Gemini"
        if ($modelloLoc) { $sotto += " con il modello " + $modelloLoc }
        if ($dataLoc) { $sotto += " il " + $dataLoc }
        $sotto += ". Il testo si puo' selezionare e copiare."
        $lblIaSotto.Text = $sotto

        Set-TestoRispostaIA -Documento $txtIaRisposta.Document -Testo $testoLoc -ColoreBase $C.Normale
        $txtIaRisposta.ScrollToHome()

        $hint = "Testo generato da un'IA: puo' contenere errori. Controlla sempre prima di seguire i consigli."
        if ($noteLoc.Count -gt 0) {
            $noteTesto = (@($noteLoc) | ForEach-Object { [string]$_ }) -join " "
            if (-not [string]::IsNullOrWhiteSpace($noteTesto)) { $hint += " Nota: " + $noteTesto }
        }
        $lblIaHint.Text = $hint
        $lblIaHint.Foreground = $C.Tenue

        $btnIaCopia.Add_Click({
            try {
                [System.Windows.Clipboard]::SetText($testoLoc)
                $lblIaHint.Text = "Risposta copiata negli appunti."
                $lblIaHint.Foreground = $C.Verde
            } catch {
                $lblIaHint.Text = "Copia non riuscita: seleziona il testo e premi Ctrl+C."
                $lblIaHint.Foreground = $C.Rosso
            }
        })

        $btnIaSalva.Add_Click({
            try {
                if (-not (Test-Path -LiteralPath $photoDir)) { New-Item -ItemType Directory -Path $photoDir -Force | Out-Null }
                $nomeSalva = "risposta_ia_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".txt"
                $percorsoSalva = Join-Path $photoDir $nomeSalva
                $intestazione = "Risposta IA - Gemini`r`n"
                if ($modelloLoc) { $intestazione += "Modello: " + $modelloLoc + "`r`n" }
                if ($dataLoc) { $intestazione += "Data: " + $dataLoc + "`r`n" }
                $intestazione += "`r`n"
                $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText($percorsoSalva, $intestazione + $testoLoc, $utf8NoBom)
                $lblIaHint.Text = ("Risposta salvata in: fotografie\" + $nomeSalva)
                $lblIaHint.Foreground = $C.Verde
            } catch {
                $lblIaHint.Text = ("Salvataggio non riuscito: " + $_.Exception.Message)
                $lblIaHint.Foreground = $C.Rosso
            }
        })
    }

    $btnIaChiudi.Add_Click({ $dlg.Close() })
    [void]$dlg.ShowDialog()
}

function Show-TriageWhitelistDialog {
    param([object[]]$Candidati)
    if ($null -eq $Candidati -or $Candidati.Count -eq 0) { return }

    [xml]$dlgXml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Conferma aggiunta a whitelist.txt"
        Width="760" Height="460"
        WindowStartupLocation="CenterOwner"
        Background="#F3F5F8"
        FontFamily="Segoe UI">
    <Grid Margin="18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <StackPanel Grid.Row="0" Margin="0,0,0,12">
            <TextBlock Text="Verifica completata: file puliti o con firma affidabile" FontSize="17" FontWeight="SemiBold" Foreground="#17202A"/>
            <TextBlock Text="Seleziona i file da aggiungere a whitelist.txt. I file dubbi (404), sospetti o malevoli non compaiono in questo elenco e restano fuori."
                       FontSize="12" Foreground="#5B6775" TextWrapping="Wrap" Margin="0,4,0,0"/>
        </StackPanel>

        <Border Grid.Row="1" Background="#FFFFFF" BorderBrush="#D8E0E8" BorderThickness="1" CornerRadius="8" Padding="8">
            <ScrollViewer VerticalScrollBarVisibility="Auto">
                <StackPanel x:Name="pnlCandWl"/>
            </ScrollViewer>
        </Border>

        <Grid Grid.Row="2" Margin="0,12,0,0">
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Left">
                <Button x:Name="btnSelTuttiWl" Content="Seleziona tutti" Height="32" Padding="12,4" Margin="0,0,8,0"/>
                <Button x:Name="btnDeselTuttiWl" Content="Deseleziona tutti" Height="32" Padding="12,4"/>
            </StackPanel>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="btnSalvaCandWl" Content="Aggiungi selezionati a whitelist.txt" Height="32" Padding="14,4" Margin="0,0,8,0" Background="#0F6CBD" Foreground="#FFFFFF" FontWeight="SemiBold" BorderThickness="0"/>
                <Button x:Name="btnChiudiCandWl" Content="Chiudi senza modificare" Height="32" Padding="12,4"/>
            </StackPanel>
        </Grid>
    </Grid>
</Window>
"@

    $reader = New-Object System.Xml.XmlNodeReader $dlgXml
    $dlg = [Windows.Markup.XamlReader]::Load($reader)
    $dlg.Owner = $window

    $pnlCand     = $dlg.FindName("pnlCandWl")
    $btnSelTutti = $dlg.FindName("btnSelTuttiWl")
    $btnDesel    = $dlg.FindName("btnDeselTuttiWl")
    $btnSalva    = $dlg.FindName("btnSalvaCandWl")
    $btnChiudi   = $dlg.FindName("btnChiudiCandWl")

    $checkboxes = New-Object System.Collections.ArrayList
    foreach ($c in $Candidati) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.IsChecked = $true
        $cb.Margin = New-Object System.Windows.Thickness(4, 5, 4, 5)
        $cb.Tag = $c
        $cb.Content = ("{0}  [{1}]  -  {2}" -f $c.Processo, $c.Sorgente, $c.Percorso)
        [void]$checkboxes.Add($cb)
        [void]$pnlCand.Children.Add($cb)
    }

    $btnSelTutti.Add_Click({
        foreach ($cb in $checkboxes) { $cb.IsChecked = $true }
    })
    $btnDesel.Add_Click({
        foreach ($cb in $checkboxes) { $cb.IsChecked = $false }
    })

    $aggiuntiTot = 0
    $btnSalva.Add_Click({
        $script:wlDialogAggiunti = 0
        $script:wlDialogGia = 0
        foreach ($cb in $checkboxes) {
            if ($cb.IsChecked -eq $true) {
                $item = $cb.Tag
                if (Add-ToWhitelist -Regola ([string]$item.Percorso)) {
                    $script:wlDialogAggiunti++
                } else {
                    $script:wlDialogGia++
                }
            }
        }
        $dlg.DialogResult = $true
        $dlg.Close()
    })
    $btnChiudi.Add_Click({
        $dlg.DialogResult = $false
        $dlg.Close()
    })

    $ok = $dlg.ShowDialog()
    if ($ok -eq $true) {
        Add-Output ("Whitelist aggiornata dalla verifica: {0} aggiunti, {1} gia' presenti." -f $script:wlDialogAggiunti, $script:wlDialogGia) $C.Verde
        $lblStato.Text = ("Whitelist aggiornata: {0} aggiunti." -f $script:wlDialogAggiunti)
        if ($script:wlDialogAggiunti -gt 0 -and -not [string]::IsNullOrWhiteSpace($script:ultimoPrima) -and -not [string]::IsNullOrWhiteSpace($script:ultimoDopo)) {
            Avvia-Confronto -Prima $script:ultimoPrima -Dopo $script:ultimoDopo
        }
    }
}

function Avvia-Verifica {
    if ($script:job) { return }
    if (-not $script:vtDisponibile) {
        Add-Output "File verifica-virustotal.ps1 non trovato nella cartella del progetto." $C.Rosso
        return
    }
    if (-not $script:vtPossibile) {
        Add-Output "Fai prima un confronto: al momento non ci sono voci DA VERIFICARE o SOSPETTO da controllare." $C.Tenue
        return
    }

    $script:wlCandidatiVT = New-Object System.Collections.ArrayList
    Clear-Output
    Add-Output "VERIFICA FILE SOSPETTI (PIPELINE A IMBUTO)" $C.Blu 13 "Bold"
    Add-Output "Livelli: Hash locale/cache -> Firma digitale -> MalwareBazaar -> MetaDefender -> VirusTotal (>= 16s/richiesta)..." $C.Tenue
    Add-Output ""
    $tabsMain.SelectedIndex = 2

    Avvia-Job -Titolo "verifica file sospetti in corso" -Modo "vt" -Blocco {
        param($script)
        & $script -NoPrompt 6>&1 2>&1
    } -Argomenti @($vtScript)
}

function Leggi-Risultato {
    param([object[]]$Righe)

    $r = @{
        VerdettoLivello = "ok"
        VerdettoTesto   = "Tutto nella norma"
        PrimaInfo       = ""
        DopoInfo        = ""
        Intervallo      = ""
        Report          = ""
        Aree            = @()
        Attenzioni      = @()
        Identiche       = 0
        GiaNote         = 0
        Dettagli        = @()
        Messaggi        = @()
    }

    $inDettagli = $false

    foreach ($riga in $Righe) {
        $testo = ([string]$riga).Trim()
        if ($testo -eq "") { continue }

        if ($testo -eq "#DETTAGLI-INIZIO") { $inDettagli = $true; continue }
        if ($testo -eq "#DETTAGLI-FINE") { $inDettagli = $false; continue }

        if ($inDettagli) {
            if ($testo.StartsWith("#D|")) { $r.Dettagli += $testo.Substring(3) }
            continue
        }

        if (-not $testo.StartsWith("#")) { continue }

        $parti = $testo.Split("|")

        switch ($parti[0]) {
            "#VERDETTO" {
                if ($parti.Count -ge 3) {
                    $r.VerdettoLivello = $parti[1]
                    $r.VerdettoTesto = $parti[2]
                }
            }
            "#FOTO" {
                if ($parti.Count -ge 3) {
                    $r.PrimaInfo = $parti[1]
                    $r.DopoInfo  = $parti[2]
                }
            }
            "#INTERVALLO" { if ($parti.Count -ge 2) { $r.Intervallo = $parti[1] } }
            "#FILE"       { if ($parti.Count -ge 2) { $r.Report = $parti[1] } }
            "#IDENTICHE"  { if ($parti.Count -ge 2) { $r.Identiche = [int]$parti[1] } }
            "#GIANOTE"    { if ($parti.Count -ge 2) { $r.GiaNote = [int]$parti[1] } }
            "#ATTENZIONE" { if ($parti.Count -ge 2) { $r.Attenzioni += $parti[1] } }
            "#MESSAGGIO"  { if ($parti.Count -ge 2) { $r.Messaggi += $parti[1] } }
            "#AREA" {
                if ($parti.Count -ge 5) {
                    $r.Aree += [PSCustomObject]@{
                        Nome       = $parti[1]
                        Nuovi      = [int]$parti[2]
                        Rimossi    = [int]$parti[3]
                        Modificati = [int]$parti[4]
                    }
                }
            }
        }
    }

    return $r
}

function Formatta-Area {
    param($Area)

    $pezzi = @()
    if ($Area.Nuovi -gt 0) {
        if ($Area.Nuovi -eq 1) { $pezzi += "1 nuovo" } else { $pezzi += "$($Area.Nuovi) nuovi" }
    }
    if ($Area.Rimossi -gt 0) {
        if ($Area.Rimossi -eq 1) { $pezzi += "1 in meno" } else { $pezzi += "$($Area.Rimossi) in meno" }
    }
    if ($Area.Modificati -gt 0) {
        if ($Area.Modificati -eq 1) { $pezzi += "1 cambiamento" } else { $pezzi += "$($Area.Modificati) cambiamenti" }
    }
    if ($pezzi.Count -eq 0) { return "" }
    return ("{0}: {1}" -f $Area.Nome, ($pezzi -join ", "))
}

function Mostra-Risultato {
    $r = $script:risultato
    if ($null -eq $r) { return }

    # 1. Banner verdetto
    if ($r.VerdettoLivello -eq "pericolo") {
        $bdVerdetto.Background = $C.RossoBg
        $bdVerdetto.BorderBrush = $C.RossoBd
        $txtVerdettoTitolo.Foreground = $C.Rosso
    } elseif ($r.VerdettoLivello -eq "attenzione") {
        $bdVerdetto.Background = $C.GialloBg
        $bdVerdetto.BorderBrush = $C.GialloBd
        $txtVerdettoTitolo.Foreground = $C.Giallo
    } else {
        $bdVerdetto.Background = $C.VerdeBg
        $bdVerdetto.BorderBrush = $C.VerdeBd
        $txtVerdettoTitolo.Foreground = $C.Verde
    }
    $txtVerdettoTitolo.Text = $r.VerdettoTesto

    $sotto = @()
    if ($r.Intervallo) { $sotto += "Intervallo: $($r.Intervallo)" }
    if ($r.PrimaInfo -and $r.DopoInfo) { $sotto += "$($r.PrimaInfo) -> $($r.DopoInfo)" }
    if ($r.Report) { $sotto += "Report: $($r.Report)" }
    $txtVerdettoSotto.Text = if ($sotto.Count -gt 0) { $sotto -join "   |   " } else { "Confronto completato." }

    # 2. Lista "Da guardare per prime"
    $lstAttenzioni.Items.Clear()
    $btnAddWhitelist.IsEnabled = $false
    if ($r.Attenzioni.Count -gt 0) {
        $secBtnStyle = $window.FindResource("SecondaryButton")
        foreach ($att in $r.Attenzioni) {
            $rowGrid = New-Object System.Windows.Controls.Grid
            $rowGrid.Tag = $att

            $colText = New-Object System.Windows.Controls.ColumnDefinition
            $colText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
            $colBtn = New-Object System.Windows.Controls.ColumnDefinition
            $colBtn.Width = [System.Windows.GridLength]::Auto
            [void]$rowGrid.ColumnDefinitions.Add($colText)
            [void]$rowGrid.ColumnDefinitions.Add($colBtn)

            $tb = New-Object System.Windows.Controls.TextBlock
            $tb.Text = "- " + $att
            $tb.TextWrapping = [System.Windows.TextWrapping]::Wrap
            $tb.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
            if ($att -match 'SOSPETTO') { $tb.Foreground = $C.Rosso }
            else { $tb.Foreground = $C.Giallo }
            [System.Windows.Controls.Grid]::SetColumn($tb, 0)
            [void]$rowGrid.Children.Add($tb)

            $btnRowWl = New-Object System.Windows.Controls.Button
            $btnRowWl.Content = "+ Whitelist"
            $btnRowWl.Style = $secBtnStyle
            $btnRowWl.Height = 24
            $btnRowWl.Padding = New-Object System.Windows.Thickness(8, 2, 8, 2)
            $btnRowWl.FontSize = 11.5
            $btnRowWl.Margin = New-Object System.Windows.Thickness(10, 0, 0, 0)
            $btnRowWl.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
            $btnRowWl.Tag = $att
            $regolaTip = Get-WhitelistRuleFromText -RawText $att
            if ($regolaTip) {
                $btnRowWl.ToolTip = ("Aggiungi alla whitelist e aggiorna: {0}" -f $regolaTip)
            }
            $btnRowWl.Add_Click({
                Invoke-WhitelistAttenzione -RawText ([string]$this.Tag)
            })
            [System.Windows.Controls.Grid]::SetColumn($btnRowWl, 1)
            [void]$rowGrid.Children.Add($btnRowWl)

            [void]$lstAttenzioni.Items.Add($rowGrid)
        }
    } else {
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Text = "Nessun elemento nuovo sospetto o da verificare rilevato."
        $tb.Tag = ""
        $tb.Foreground = $C.Verde
        $tb.TextWrapping = [System.Windows.TextWrapping]::Wrap
        [void]$lstAttenzioni.Items.Add($tb)
    }

    # 3. Griglia aree modificate
    $righeAree = @()
    foreach ($a in $r.Aree) {
        $righeAree += [PSCustomObject]@{
            Area       = $a.Nome
            Nuovi      = $a.Nuovi
            Rimossi    = $a.Rimossi
            Modificati = $a.Modificati
        }
    }
    $dgAree.ItemsSource = $righeAree

    $note = @()
    if ($r.Identiche -gt 0) {
        if ($r.Identiche -eq 1) { $note += "1 altra area non e' cambiata." }
        else { $note += "$($r.Identiche) altre aree non sono cambiate." }
    }
    if ($r.GiaNote -gt 0) {
        $note += ("{0} elementi da verificare erano gia' presenti prima e non sono cambiati." -f $r.GiaNote)
    }
    foreach ($m in $r.Messaggi) { $note += $m }
    $lblNoteRiepilogo.Text = ($note -join "  ")

    # 4. Dettagli tecnici nella tab dedicata
    Clear-Output
    Add-Output $r.VerdettoTesto $C.Blu 13 "Bold"
    if ($sotto.Count -gt 0) { Add-Output ($sotto -join "   |   ") $C.Tenue }
    Add-Output ""

    if ($r.Dettagli.Count -gt 0) {
        foreach ($d in $r.Dettagli) {
            if ($d -eq "") { Add-Output ""; continue }
            $pos = $d.IndexOf("|")
            if ($pos -lt 0) {
                Add-Output $d $C.Normale 9.5 "Normal" "Consolas"
                continue
            }
            $nomeColore = $d.Substring(0, $pos)
            $testo = $d.Substring($pos + 1)
            $colore = $C.Normale
            switch ($nomeColore) {
                "Green"    { $colore = $C.Verde }
                "Red"      { $colore = $C.Rosso }
                "Yellow"   { $colore = $C.Giallo }
                "Cyan"     { $colore = $C.Blu }
                "DarkGray" { $colore = $C.Tenue }
                "Gray"     { $colore = $C.Tenue }
                "Magenta"  { $colore = $C.Normale }
            }
            Add-Output $testo $colore 9.5 "Normal" "Consolas"
        }
    } else {
        Add-Output "Nessun dettaglio tecnico aggiuntivo disponibile." $C.Tenue
    }
}

# ------------------------------------------------------------
# TIMER DI POLLING JOB (su thread UI WPF)
# ------------------------------------------------------------

$script:timer = New-Object System.Windows.Threading.DispatcherTimer
$script:timer.Interval = [TimeSpan]::FromMilliseconds(500)

$script:timer.Add_Tick({
    if (-not $script:job) {
        $script:timer.Stop()
        return
    }

    $modo = $script:jobModo
    $nuovo = @(Receive-Job -Job $script:job 2>&1)
    if ($modo -eq "confronto" -or $modo -eq "ia") {
        foreach ($r in $nuovo) {
            $testoR = ([string]$r).Trim()
            if ($modo -eq "ia" -and $testoR.StartsWith("#IA-STATO|")) {
                $lblStato.Text = "In corso: " + $testoR.Substring(10)
                continue
            }
            [void]$script:buffer.Add($r)
        }
    } else {
        foreach ($riga in $nuovo) {
            $testoR = ([string]$riga).Trim()
            if ($modo -eq "vt" -and $testoR.StartsWith("#WL-CAND|")) {
                try {
                    $json = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($testoR.Substring(9)))
                    [void]$script:wlCandidatiVT.Add(($json | ConvertFrom-Json))
                } catch {}
                continue
            }
            Add-Riga $riga
        }
    }

    $stato = [string]$script:job.State
    if ($stato -eq "Completed" -or $stato -eq "Failed" -or $stato -eq "Stopped") {
        $resto = @(Receive-Job -Job $script:job 2>&1)
        if ($modo -eq "confronto" -or $modo -eq "ia") {
            foreach ($r in $resto) {
                $testoR = ([string]$r).Trim()
                if ($modo -eq "ia" -and $testoR.StartsWith("#IA-STATO|")) {
                    $lblStato.Text = "In corso: " + $testoR.Substring(10)
                    continue
                }
                [void]$script:buffer.Add($r)
            }
        } else {
            foreach ($riga in $resto) {
                $testoR = ([string]$riga).Trim()
                if ($modo -eq "vt" -and $testoR.StartsWith("#WL-CAND|")) {
                    try {
                        $json = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($testoR.Substring(9)))
                        [void]$script:wlCandidatiVT.Add(($json | ConvertFrom-Json))
                    } catch {}
                    continue
                }
                Add-Riga $riga
            }
        }

        $rispostaIA = $null
        if ($stato -eq "Failed") {
            $motivo = ""
            try { $motivo = [string]$script:job.ChildJobs[0].JobStateInfo.Reason } catch { $motivo = "" }
            Add-Output ""
            Add-Output ("Il lavoro e' terminato con un errore. " + $motivo) $C.Rosso
            if ($modo -eq "ia") {
                $testoErr = ("Errore interno durante l'invio. " + $motivo).Trim()
                $rispostaIA = @{ Errore = $testoErr; Testo = ""; Modello = ""; Data = ""; Note = @() }
            }
        } elseif ($modo -eq "confronto") {
            $script:risultato = Leggi-Risultato -Righe @($script:buffer)
            $script:vtPossibile = ($script:risultato.Attenzioni.Count -gt 0)
            Mostra-Risultato
        } elseif ($modo -eq "foto") {
            Carica-Fotografie -SelezionaUltimaDopo
            Add-Output ""
        } elseif ($modo -eq "ia") {
            $ia = Leggi-RispostaIA -Righe @($script:buffer)
            if (-not $ia.Errore -and [string]::IsNullOrWhiteSpace($ia.Testo)) {
                $ia.Errore = "Gemini ha restituito una risposta vuota. Riprova."
            }
            if ($ia.Errore) {
                Add-Output ("Invio non riuscito: " + $ia.Errore) $C.Rosso
            } else {
                Add-Output ("Risposta ricevuta da Gemini (modello " + $ia.Modello + ", " + $ia.Testo.Length + " caratteri).") $C.Verde
            }
            $rispostaIA = $ia
        } else {
            Add-Output ""
        }

        Remove-Job -Job $script:job -Force -ErrorAction SilentlyContinue
        $script:job = $null
        $script:jobTitolo = ""
        $script:jobModo = ""
        $script:timer.Stop()
        Set-Occupato $false

        if ($modo -eq "ia") {
            if ($null -eq $rispostaIA) {
                $rispostaIA = @{ Errore = "Errore interno durante l'invio. Riprova."; Testo = ""; Modello = ""; Data = ""; Note = @() }
            }
            if (-not [string]::IsNullOrWhiteSpace($rispostaIA.Errore)) {
                $lblStato.Text = "Invio non riuscito"
                Show-RispostaIA -Testo "" -Errore $rispostaIA.Errore
            } else {
                $lblStato.Text = "Risposta di Gemini ricevuta"
                Show-RispostaIA -Testo $rispostaIA.Testo -Modello $rispostaIA.Modello -Data $rispostaIA.Data -Note $rispostaIA.Note
            }
        } elseif ($modo -eq "vt" -and $script:wlCandidatiVT -and $script:wlCandidatiVT.Count -gt 0) {
            $lblStato.Text = ("Verifica completata: {0} file approvati da confermare" -f $script:wlCandidatiVT.Count)
            Show-TriageWhitelistDialog -Candidati @($script:wlCandidatiVT)
        } else {
            $lblStato.Text = "Pronto"
        }
    }
})

# ------------------------------------------------------------
# EVENTI
# ------------------------------------------------------------

$btnFoto.Add_Click({ Avvia-Fotografia })

$btnConfronto.Add_Click({
    $p = if ($cmbPrima.SelectedItem) { $cmbPrima.SelectedItem.NomeFile } else { "" }
    $d = if ($cmbDopo.SelectedItem) { $cmbDopo.SelectedItem.NomeFile } else { "" }
    Avvia-Confronto -Prima $p -Dopo $d
})

$btnDettagli.Add_Click({
    if ($null -eq $script:risultato) { return }
    $script:dettagliOn = -not $script:dettagliOn
    if ($script:dettagliOn) {
        $btnDettagli.Content = "Torna al riepilogo"
        $tabsMain.SelectedIndex = 2
    } else {
        $btnDettagli.Content = "Mostra dettagli tecnici"
        $tabsMain.SelectedIndex = 0
    }
})

$tabsMain.Add_SelectionChanged({
    if ($null -eq $script:risultato) { return }
    if ($tabsMain.SelectedIndex -eq 2) {
        $script:dettagliOn = $true
        $btnDettagli.Content = "Torna al riepilogo"
    } elseif ($tabsMain.SelectedIndex -eq 0) {
        $script:dettagliOn = $false
        $btnDettagli.Content = "Mostra dettagli tecnici"
    }
})

$btnResoconto.Add_Click({ Avvia-Resoconto })

$btnCopiaResoconto.Add_Click({
    $resPath = Join-Path $scriptDir "resoconto.txt"
    if (Test-Path -LiteralPath $resPath) {
        $testo = Get-Content -LiteralPath $resPath -Raw -Encoding UTF8
        [System.Windows.Clipboard]::SetText($testo)
        $lblStato.Text = "Resoconto AI copiato negli appunti."
    }
})

$btnApriResoconto.Add_Click({
    $resPath = Join-Path $scriptDir "resoconto.txt"
    if (Test-Path -LiteralPath $resPath) {
        Start-Process -FilePath $resPath
    }
})

$btnInviaIA.Add_Click({ Avvia-InvioIA })

$btnApriReport.Add_Click({
    if ($null -ne $script:risultato -and $script:risultato.Report) {
        $repPath = Join-Path $photoDir $script:risultato.Report
        if (Test-Path -LiteralPath $repPath) {
            Start-Process -FilePath $repPath
        }
    }
})

$btnVT.Add_Click({ Avvia-Verifica })

$btnWhitelist.Add_Click({ Show-WhitelistDialog })

$lstAttenzioni.Add_SelectionChanged({
    $sel = $lstAttenzioni.SelectedItem
    $btnAddWhitelist.IsEnabled = ($null -ne $sel -and -not [string]::IsNullOrWhiteSpace([string]$sel.Tag))
})

$btnAddWhitelist.Add_Click({
    $sel = $lstAttenzioni.SelectedItem
    if ($null -eq $sel) { return }
    Invoke-WhitelistAttenzione -RawText ([string]$sel.Tag)
})

$btnApriCartella.Add_Click({
    if (-not (Test-Path -LiteralPath $photoDir)) {
        New-Item -ItemType Directory -Path $photoDir -Force | Out-Null
    }
    Start-Process -FilePath "explorer.exe" -ArgumentList $photoDir
})

$btnAggiornaFoto.Add_Click({ Carica-Fotografie })

$btnRinominaEtichetta.Add_Click({ Invoke-RinominaEtichetta })

$btnApriFotoMd.Add_Click({
    $sel = $dgFoto.SelectedItem
    if ($null -ne $sel -and (Test-Path -LiteralPath $sel.MdPath)) {
        Start-Process -FilePath $sel.MdPath
    }
})

$dgFoto.Add_SelectionChanged({
    $nSel = @($dgFoto.SelectedItems).Count
    $btnEliminaFoto.IsEnabled = ($nSel -ge 1) -and ($null -eq $script:job)
    $btnRinominaEtichetta.IsEnabled = ($nSel -eq 1) -and ($null -eq $script:job)
})

$btnEliminaFoto.Add_Click({
    Invoke-EliminaFotografie -Foto @($dgFoto.SelectedItems)
})

$btnEliminaTutteFoto.Add_Click({
    Invoke-EliminaFotografie -Foto @($script:fotoLista)
})

$btnPulisciLog.Add_Click({ Clear-Output })

$txtEtichetta.Add_KeyDown({
    param($sender, $e)
    if ($e.Key -eq [System.Windows.Input.Key]::Enter) {
        $e.Handled = $true
        Avvia-Fotografia
    }
})

$window.Add_Closing({
    if ($script:job) {
        Remove-Job -Job $script:job -Force -ErrorAction SilentlyContinue
        $script:job = $null
    }
})

# ------------------------------------------------------------
# AVVIO
# ------------------------------------------------------------

Carica-Fotografie

$resPathInit = Join-Path $scriptDir "resoconto.txt"
$script:resocontoDisponibile = Test-Path -LiteralPath $resPathInit
$btnCopiaResoconto.IsEnabled = $script:resocontoDisponibile
$btnApriResoconto.IsEnabled  = $script:resocontoDisponibile
$haReportInit = @(Get-ChildItem -LiteralPath $photoDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue).Count -gt 0
$btnInviaIA.IsEnabled = ($script:resocontoDisponibile -or $haReportInit) -and $script:geminiDisponibile

if (-not $isAdmin) {
    Add-Output "Avviso: non amministratore. Alcuni dati (Prefetch, eventi Defender, cartelle protette) possono mancare." $C.Giallo
    Add-Output "Per una fotografia completa chiudi e avvia 'avvia.bat' come amministratore." $C.Giallo
    Add-Output ""
}

if (-not $script:vtDisponibile) {
    Add-Output "Nota: verifica-virustotal.ps1 non trovato - il pulsante 'Verifica su VirusTotal' e' disattivato." $C.Tenue
    Add-Output ""
}

if (-not $script:geminiDisponibile) {
    Add-Output "Nota: invia-gemini.ps1 non trovato - il pulsante 'Invia resoconto IA' e' disattivato." $C.Tenue
    Add-Output ""
} else {
    $chiaveGeminiTrovata = (-not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable("GEMINI_API_KEY")))
    if (-not $chiaveGeminiTrovata) {
        foreach ($nf in @("gemini api.txt", "chiave-gemini.txt", "gemini-api-key.txt")) {
            if (Test-Path -LiteralPath (Join-Path $scriptDir $nf)) { $chiaveGeminiTrovata = $true; break }
        }
    }
    if (-not $chiaveGeminiTrovata) {
        Add-Output "Nota: per 'Invia resoconto IA' salva la chiave di Google AI Studio nel file 'gemini api.txt' nella cartella del programma." $C.Tenue
        Add-Output ""
    }
}

if ($script:fotoLista.Count -lt 2) {
    $txtVerdettoSotto.Text = "Scatta almeno due fotografie (prima e dopo una operazione) per poterle confrontare."
    Add-Output "Per iniziare: premi 'Scatta fotografia', poi fai l'operazione da controllare e scatta una seconda fotografia." $C.Tenue
} else {
    $txtVerdettoSotto.Text = ("Hai {0} fotografie salvate. Premi 'Confronta selezionate' oppure 'Confronta piu' vecchia -> piu' recente'." -f $script:fotoLista.Count)
    Add-Output ("Hai {0} fotografie salvate. Premi 'Confronta' per analizzare i cambiamenti." -f $script:fotoLista.Count) $C.Tenue
}

[void]$window.ShowDialog()
