using System.Windows;
using PadSwitch.Core;
using PadSwitch.Windows;

namespace PadSwitch.App;

public partial class MainWindow : Window
{
    private readonly ConsoleSessionReader session = new();

    public MainWindow()
    {
        InitializeComponent();
        RefreshSession(this, new RoutedEventArgs());
    }

    private void RefreshSession(object sender, RoutedEventArgs e)
    {
        SessionStatus.Text = session.Read() switch
        {
            SessionState.Locked => "Bloccata",
            SessionState.Unlocked => "Sbloccata",
            _ => "Indeterminata"
        };
    }
}
