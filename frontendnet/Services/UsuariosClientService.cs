using frontendnet.Models;
using System.Text.Json;

namespace frontendnet.Services;

public class UsuariosClientService(HttpClient client)
{
    public async Task<List<Usuario>?> GetAsync()
    {
        return await client.GetFromJsonAsync<List<Usuario>>("api/usuarios");
    }

    public async Task<Usuario?> GetAsync(string email)
    {
        return await client.GetFromJsonAsync<Usuario>($"api/usuarios/{email}");
    }

    public async Task SolicitaRegistroAsync(RegistroUsuarioAdmin usuario)
    {
        var response = await client.PostAsJsonAsync($"api/usuarios", usuario);
        await EnsureSuccessAsync(response);
    }

    public async Task VerificaRegistroAsync(VerificarRegistro registro)
    {
        var response = await client.PostAsJsonAsync("api/usuarios/verificar", registro);
        await EnsureSuccessAsync(response);
    }

    public async Task PutAsync(Usuario usuario)
    {
        var response = await client.PutAsJsonAsync($"api/usuarios/{usuario.Email}", usuario);
        response.EnsureSuccessStatusCode();
    }

    public async Task DeleteAsync(string email)
    {
        var response = await client.DeleteAsync($"api/usuarios/{email}");
        response.EnsureSuccessStatusCode();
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