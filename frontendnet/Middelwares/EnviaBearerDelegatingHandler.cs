using System.Security.Claims;
using System.Net;

namespace frontendnet.Middlewares;

public class EnviaBearerDelegatingHandler(IHttpContextAccessor httpContextAccessor) : DelegatingHandler
{
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var httpContext = httpContextAccessor.HttpContext;
        var jwt = httpContext?.User.FindFirstValue("jwt");
        if (!string.IsNullOrWhiteSpace(jwt))
            request.Headers.Add("Authorization", "Bearer " + jwt);

        var clientIp = ObtenerIpCliente(httpContext);
        if (!string.IsNullOrWhiteSpace(clientIp))
            request.Headers.TryAddWithoutValidation("X-Original-Client-IP", clientIp);

        return base.SendAsync(request, cancellationToken);
    }

    private static string? ObtenerIpCliente(HttpContext? httpContext)
    {
        if (httpContext is null)
            return null;

        var candidatas = new List<string>();

        AgregarCandidatasDesdeHeader(candidatas, httpContext.Request.Headers["X-Original-Client-IP"]);
        AgregarCandidatasDesdeHeader(candidatas, httpContext.Request.Headers["X-Forwarded-For"]);
        AgregarCandidatasDesdeHeader(candidatas, httpContext.Request.Headers["X-Real-IP"]);
        AgregarCandidatasDesdeForwarded(candidatas, httpContext.Request.Headers["Forwarded"]);

        if (httpContext.Connection.RemoteIpAddress is not null)
            candidatas.Add(httpContext.Connection.RemoteIpAddress.ToString());

        var publica = candidatas
            .Select(NormalizarIp)
            .FirstOrDefault(ip => ip is not null && !EsPrivadaOLocal(ip));
        if (!string.IsNullOrWhiteSpace(publica))
            return publica;

        return candidatas
            .Select(NormalizarIp)
            .FirstOrDefault(ip => ip is not null);
    }

    private static void AgregarCandidatasDesdeHeader(List<string> destino, string? valor)
    {
        if (string.IsNullOrWhiteSpace(valor))
            return;

        foreach (var item in valor.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
            destino.Add(item);
    }

    private static void AgregarCandidatasDesdeForwarded(List<string> destino, string? valor)
    {
        if (string.IsNullOrWhiteSpace(valor))
            return;

        var entradas = valor.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        foreach (var entrada in entradas)
        {
            var segmentos = entrada.Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
            foreach (var segmento in segmentos)
            {
                var partes = segmento.Split('=', 2, StringSplitOptions.TrimEntries);
                if (partes.Length != 2)
                    continue;

                if (!partes[0].Equals("for", StringComparison.OrdinalIgnoreCase))
                    continue;

                destino.Add(partes[1]);
            }
        }
    }

    private static string? NormalizarIp(string? valor)
    {
        if (string.IsNullOrWhiteSpace(valor))
            return null;

        var ipTexto = valor.Trim().Trim('"');

        if (ipTexto.StartsWith('[') && ipTexto.EndsWith(']'))
            ipTexto = ipTexto[1..^1];

        if (ipTexto.StartsWith("::ffff:", StringComparison.OrdinalIgnoreCase))
            ipTexto = ipTexto[7..];

        var idx = ipTexto.LastIndexOf(':');
        if (idx > -1 && ipTexto.IndexOf(':') == idx)
        {
            var posibleIp = ipTexto[..idx];
            var posiblePuerto = ipTexto[(idx + 1)..];
            if (IPAddress.TryParse(posibleIp, out _) && posiblePuerto.All(char.IsDigit))
                ipTexto = posibleIp;
        }

        return IPAddress.TryParse(ipTexto, out var ip) ? ip.ToString() : null;
    }

    private static bool EsPrivadaOLocal(string ipTexto)
    {
        if (!IPAddress.TryParse(ipTexto, out var ip))
            return false;

        if (IPAddress.IsLoopback(ip))
            return true;

        if (ip.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork)
        {
            var b = ip.GetAddressBytes();
            return b[0] == 10
                || (b[0] == 172 && b[1] >= 16 && b[1] <= 31)
                || (b[0] == 192 && b[1] == 168)
                || (b[0] == 169 && b[1] == 254)
                || b[0] == 127;
        }

        var bytes = ip.GetAddressBytes();
        var esUla = bytes.Length > 0 && (bytes[0] & 0xFE) == 0xFC;

        return ip.IsIPv6LinkLocal || ip.IsIPv6SiteLocal || esUla;
    }
}