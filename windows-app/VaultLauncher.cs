using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Threading;
using System.Windows.Forms;

namespace VaultLauncher
{
    internal static class Program
    {
        private const string BaseUrl = "http://127.0.0.1:7788";

        [STAThread]
        private static void Main()
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory;
            string nodeExe = Path.Combine(baseDir, "runtime", "node.exe");
            if (!File.Exists(nodeExe)) nodeExe = "node.exe";

            string serverJs = Path.Combine(baseDir, "server", "server.js");
            if (!File.Exists(serverJs)) serverJs = Path.GetFullPath(Path.Combine(baseDir, "..", "server.js"));
            if (!File.Exists(serverJs))
            {
                MessageBox.Show("未找到 server.js，请确认压缩包已完整解压。", "Vault 文件库", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            string storeDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Vault 文件库", "vault-store");
            Directory.CreateDirectory(storeDir);

            if (!IsServerUp())
            {
                var psi = new ProcessStartInfo
                {
                    FileName = nodeExe,
                    Arguments = "--max-old-space-size=256 --optimize-for-size --no-compilation-cache \"" + serverJs + "\"",
                    WorkingDirectory = Path.GetDirectoryName(serverJs),
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    WindowStyle = ProcessWindowStyle.Hidden
                };
                psi.EnvironmentVariables["VAULT_STORE_DIR"] = storeDir;
                psi.EnvironmentVariables["PORT"] = "7788";
                try
                {
                    Process.Start(psi);
                }
                catch (Exception ex)
                {
                    MessageBox.Show("启动本地服务失败：" + ex.Message, "Vault 文件库", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return;
                }

                bool ready = false;
                for (int i = 0; i < 45; i++)
                {
                    Thread.Sleep(200);
                    if (IsServerUp()) { ready = true; break; }
                }
                if (!ready)
                {
                    MessageBox.Show("本地服务启动超时（端口 7788）。", "Vault 文件库", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
            }

            LaunchDesktopWindow();
        }

        private static bool IsServerUp()
        {
            try
            {
                var req = (HttpWebRequest)WebRequest.Create(BaseUrl + "/api/status");
                req.Timeout = 800;
                using (var resp = (HttpWebResponse)req.GetResponse())
                {
                    return resp.StatusCode == HttpStatusCode.OK;
                }
            }
            catch { return false; }
        }

        private static void LaunchDesktopWindow()
        {
            string[] candidates = {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "Microsoft", "Edge", "Application", "msedge.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Microsoft", "Edge", "Application", "msedge.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Google", "Chrome", "Application", "chrome.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "Google", "Chrome", "Application", "chrome.exe")
            };
            foreach (string browser in candidates)
            {
                if (File.Exists(browser))
                {
                    Process.Start(new ProcessStartInfo
                    {
                        FileName = browser,
                        Arguments = "--app=" + BaseUrl + "/?app=1 --window-size=1400,880",
                        UseShellExecute = false
                    });
                    return;
                }
            }
            Process.Start(new ProcessStartInfo { FileName = BaseUrl + "/", UseShellExecute = true });
        }
    }
}
