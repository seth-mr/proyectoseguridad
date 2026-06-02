using frontendnet.Models;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authentication;
using System.Security.Claims;
using System.Net.Http.Json;
using System.Text.Json;

namespace frontendnet.Services;

public class AuthClientService(HttpClient client, IHttpContextAccessor httpContextAccessor)
{
    public async Task<AuthUser> ObtenTokenAsync(string email, string password)
    {
        Login usuario = new() { Email = email, Password = password };
        // Realizo la llamada al web API
        var response = await client.PostAsJsonAsync("api/auth", usuario);
        await EnsureSuccessAsync(response);
        var token = await response.Content.ReadFromJsonAsync<AuthUser>();

        return token!;
    }

    public async Task<AuthUser> RefrescaTokenAsync(string refreshToken)
    {
        var response = await client.PostAsJsonAsync("api/auth/refresh", new { refreshToken });
        await EnsureSuccessAsync(response);
        var token = await response.Content.ReadFromJsonAsync<AuthUser>();

        return token!;
    }

    public async Task RevocaRefreshTokenAsync(string? refreshToken)
    {
        if (string.IsNullOrWhiteSpace(refreshToken))
            return;

        var response = await client.PostAsJsonAsync("api/auth/logout", new { refreshToken });
        if (!response.IsSuccessStatusCode)
            return;
    }

    public async Task SolicitaRegistroAsync(RegistroUsuario registro)
    {
        var response = await client.PostAsJsonAsync("api/auth/registro", registro);
        await EnsureSuccessAsync(response);
    }

    public async Task VerificaRegistroAsync(VerificarRegistro registro)
    {
        var response = await client.PostAsJsonAsync("api/auth/registro/verificar", registro);
        await EnsureSuccessAsync(response);
    }

    public async Task IniciaSesionAsync(List<Claim> claims)
    {
        var claimsIdentity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        var authProperties = new AuthenticationProperties();
        await httpContextAccessor.HttpContext!.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, new ClaimsPrincipal(claimsIdentity), authProperties);
    }

    private static async Task EnsureSuccessAsync(HttpResponseMessage response)
    {
        if (response.IsSuccessStatusCode)
            return;

        string? message = null;
        try
        {
            var apiResponse = await response.Content.ReadFromJsonAsync<ApiMessageResponse>(new JsonSerializerOptions
            {
                PropertyNameCaseInsensitive = true
            });
            message = apiResponse?.Message;
        }
        catch (JsonException)
        {
            message = null;
        }

        throw new HttpRequestException(message ?? "No ha sido posible completar la operacion.", null, response.StatusCode);
    }
}
