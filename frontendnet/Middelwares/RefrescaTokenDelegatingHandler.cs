using System.Security.Claims;
using frontendnet.Services;
using frontendnet.Models;

namespace frontendnet.Middlewares;

public class RefrescaTokenDelegatingHandler(AuthClientService auth, IHttpContextAccessor httpContextAccessor) : DelegatingHandler
{
    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var response = await base.SendAsync(request, cancellationToken);

        if (response.StatusCode == System.Net.HttpStatusCode.Unauthorized)
        {
            var refreshToken = httpContextAccessor.HttpContext?.User.FindFirstValue("refreshToken");
            if (string.IsNullOrWhiteSpace(refreshToken))
                return response;

            try
            {
                var token = await auth.RefrescaTokenAsync(refreshToken);
                await IniciaSesionConTokenAsync(token);

                var retryRequest = await CloneRequestAsync(request, cancellationToken);
                retryRequest.Headers.Remove("Authorization");
                retryRequest.Headers.TryAddWithoutValidation("Authorization", "Bearer " + token.Jwt);

                response.Dispose();
                return await base.SendAsync(retryRequest, cancellationToken);
            }
            catch (HttpRequestException)
            {
                return response;
            }
        }

        if (response.Headers.Contains("Set-Authorization"))
        {
            string jwt = response.Headers.GetValues("Set-Authorization").FirstOrDefault()!;
            var claims = new List<Claim>
            {
                // Todo esto se guarda en la Cookie
                new(ClaimTypes.Name, httpContextAccessor.HttpContext?.User.FindFirstValue(ClaimTypes.Name)!),
                new(ClaimTypes.GivenName, httpContextAccessor.HttpContext?.User.FindFirstValue(ClaimTypes.GivenName)!),
                new("jwt", jwt),
                new("refreshToken", httpContextAccessor.HttpContext?.User.FindFirstValue("refreshToken")!),
                new(ClaimTypes.Role, httpContextAccessor.HttpContext?.User.FindFirstValue(ClaimTypes.Role)!),
            };
            await auth.IniciaSesionAsync(claims);
        }
        return response;
    }

    private async Task IniciaSesionConTokenAsync(AuthUser token)
    {
        var claims = new List<Claim>
        {
            new(ClaimTypes.Name, token.Email),
            new(ClaimTypes.GivenName, token.Nombre),
            new("jwt", token.Jwt),
            new("refreshToken", token.RefreshToken),
            new(ClaimTypes.Role, token.Rol),
        };

        await auth.IniciaSesionAsync(claims);
    }

    private static async Task<HttpRequestMessage> CloneRequestAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var clone = new HttpRequestMessage(request.Method, request.RequestUri)
        {
            Version = request.Version,
            VersionPolicy = request.VersionPolicy
        };

        foreach (var header in request.Headers)
            clone.Headers.TryAddWithoutValidation(header.Key, header.Value);

        if (request.Content is not null)
        {
            var contentBytes = await request.Content.ReadAsByteArrayAsync(cancellationToken);
            clone.Content = new ByteArrayContent(contentBytes);
            foreach (var header in request.Content.Headers)
                clone.Content.Headers.TryAddWithoutValidation(header.Key, header.Value);
        }

        return clone;
    }
}
