using frontendnet.Models;
using System.Text.Json;

namespace frontendnet.Services;

public class BitacoraClientService(HttpClient client)
{
    public async Task<List<Bitacora>?> GetAsync()
    {
        return await client.GetFromJsonAsync<List<Bitacora>>("api/bitacora");
    }

    public async Task PostCompraAsync(CompraBitacoraRequest compra)
    {
        var response = await client.PostAsJsonAsync("api/bitacora/compra", compra);
        await EnsureSuccessAsync(response);
    }

    public async Task PostLogoutAsync()
    {
        var response = await client.PostAsync("api/bitacora/logout", null);
        await EnsureSuccessAsync(response);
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