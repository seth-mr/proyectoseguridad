using frontendnet.Models;
using frontendnet.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using System.Security.Claims;
using System.Text.Json;

namespace frontendnet;

[Authorize(Roles = "Usuario")]
public class CarritoController(ProductosClientService productos, BitacoraClientService bitacora, IConfiguration configuration) : Controller
{
    private const string CarritoSessionKeyPrefix = "carrito";

    public async Task<IActionResult> Index()
    {
        try
        {
            var carrito = await ConstruirCarritoAsync();
            ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
            return View(carrito);
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
            throw;
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Agregar(int id, string? returnUrl = null)
    {
        try
        {
            var producto = await productos.GetAsync(id);
            if (producto == null)
                return NotFound();

            var carrito = ObtenerItemsCarrito();
            var itemExistente = carrito.FirstOrDefault(item => item.ProductoId == id);
            var maxCantidad = producto.ObtenerDisponibilidadMaxima();

            if (itemExistente == null)
            {
                carrito.Add(new CarritoItem { ProductoId = id, Cantidad = 1 });
            }
            else
            {
                itemExistente.Cantidad = Math.Min(itemExistente.Cantidad + 1, maxCantidad);
            }

            GuardarItemsCarrito(carrito);
            var toastMessage = $"\"{producto.Titulo}\" se agregó al carrito.";
            if (EsSolicitudAjax())
                return Json(new { message = toastMessage });

            TempData["CartToastMessage"] = toastMessage;
            return RedirigirARetornoOLocal(returnUrl);
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
            throw;
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ActualizarCantidad(int id, int cantidad)
    {
        try
        {
            var carrito = ObtenerItemsCarrito();
            var itemExistente = carrito.FirstOrDefault(item => item.ProductoId == id);
            if (itemExistente == null)
                return RedirectToAction(nameof(Index));

            if (cantidad <= 0)
            {
                carrito.Remove(itemExistente);
                GuardarItemsCarrito(carrito);
                return RedirectToAction(nameof(Index));
            }

            var producto = await productos.GetAsync(id);
            if (producto == null)
            {
                carrito.Remove(itemExistente);
                GuardarItemsCarrito(carrito);
                return RedirectToAction(nameof(Index));
            }

            itemExistente.Cantidad = Math.Clamp(cantidad, 1, producto.ObtenerDisponibilidadMaxima());
            GuardarItemsCarrito(carrito);
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
            throw;
        }
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult Eliminar(int id)
    {
        var carrito = ObtenerItemsCarrito();
        var itemExistente = carrito.FirstOrDefault(item => item.ProductoId == id);
        if (itemExistente != null)
        {
            carrito.Remove(itemExistente);
            GuardarItemsCarrito(carrito);
        }

        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Comprar()
    {
        try
        {
            var carrito = await ConstruirCarritoAsync();
            if (carrito.Productos.Count == 0)
            {
                TempData["CartToastMessage"] = "Tu carrito está vacío.";
                return RedirectToAction(nameof(Index));
            }

            await bitacora.PostCompraAsync(new CompraBitacoraRequest
            {
                Articulos = carrito.Productos.Select(item => new CompraBitacoraItem
                {
                    ProductoId = item.Producto.ProductoId ?? 0,
                    Cantidad = item.Cantidad,
                    Subtotal = item.Subtotal
                }).ToList(),
                TotalCompra = carrito.Total
            });

            GuardarItemsCarrito([]);
            TempData["CartToastMessage"] = "Compra realizada correctamente.";
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");

            TempData["CartToastMessage"] = ex.Message;
            TempData["CartToastVariant"] = "danger";
            return RedirectToAction(nameof(Index));
        }
    }

    private async Task<CarritoViewModel> ConstruirCarritoAsync()
    {
        var itemsGuardados = ObtenerItemsCarrito();
        var vista = new CarritoViewModel();
        var itemsActualizados = new List<CarritoItem>();

        foreach (var item in itemsGuardados)
        {
            var producto = await productos.GetAsync(item.ProductoId);
            if (producto == null)
                continue;

            var maxCantidad = producto.ObtenerDisponibilidadMaxima();
            var cantidadNormalizada = Math.Clamp(item.Cantidad, 1, maxCantidad);

            vista.Productos.Add(new CarritoLineaViewModel
            {
                Producto = producto,
                Cantidad = cantidadNormalizada,
                MaxCantidad = maxCantidad
            });

            itemsActualizados.Add(new CarritoItem
            {
                ProductoId = item.ProductoId,
                Cantidad = cantidadNormalizada
            });
        }

        GuardarItemsCarrito(itemsActualizados);
        return vista;
    }

    private List<CarritoItem> ObtenerItemsCarrito()
    {
        var json = HttpContext.Session.GetString(ObtenerClaveCarrito());
        if (string.IsNullOrWhiteSpace(json))
            return [];

        return JsonSerializer.Deserialize<List<CarritoItem>>(json) ?? [];
    }

    private void GuardarItemsCarrito(List<CarritoItem> items)
    {
        var carritoSessionKey = ObtenerClaveCarrito();

        if (items.Count == 0)
        {
            HttpContext.Session.Remove(carritoSessionKey);
            return;
        }

        HttpContext.Session.SetString(carritoSessionKey, JsonSerializer.Serialize(items));
    }

    private IActionResult RedirigirARetornoOLocal(string? returnUrl)
    {
        if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl))
            return LocalRedirect(returnUrl);

        return RedirectToAction("Index", "Comprar");
    }

    private bool EsSolicitudAjax()
    {
        return string.Equals(Request.Headers["X-Requested-With"], "XMLHttpRequest", StringComparison.OrdinalIgnoreCase);
    }

    private string ObtenerClaveCarrito()
    {
        var usuario = User.FindFirstValue(ClaimTypes.Name);
        if (string.IsNullOrWhiteSpace(usuario))
            return CarritoSessionKeyPrefix;

        return $"{CarritoSessionKeyPrefix}:{usuario.Trim().ToLowerInvariant()}";
    }
}
