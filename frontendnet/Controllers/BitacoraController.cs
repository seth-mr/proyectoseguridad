using frontendnet.Models;
using frontendnet.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace frontendnet;

[Authorize(Roles = "Administrador")]
public class BitacoraController(BitacoraClientService bitacora) : Controller
{
    public async Task<IActionResult> IndexAsync()
    {
        var resultado = await ObtenerBitacoraFiltradaAsync(entry => !EsAccionCompra(entry.Accion));
        if (resultado is IActionResult redireccion)
            return redireccion;

        ViewData["Title"] = "Bitácora";
        ViewData["SubTitle"] = "Listado";
        return View("Index", resultado);
    }

    public async Task<IActionResult> HistorialComprasAsync()
    {
        var resultado = await ObtenerBitacoraFiltradaAsync(entry => EsAccionCompra(entry.Accion));
        if (resultado is IActionResult redireccion)
            return redireccion;

        ViewData["Title"] = "Historial de compras";
        ViewData["SubTitle"] = "Listado";
        return View("Index", resultado);
    }

    private async Task<object> ObtenerBitacoraFiltradaAsync(Func<Bitacora, bool> filtro)
    {
        List<Bitacora>? lista = [];
        try
        {
            lista = await bitacora.GetAsync();
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }

        return (lista ?? []).Where(filtro).ToList();
    }

    private static bool EsAccionCompra(string? accion)
        => !string.IsNullOrWhiteSpace(accion)
        && accion.StartsWith("usuario.compra", StringComparison.OrdinalIgnoreCase);
}