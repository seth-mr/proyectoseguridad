using System.Security.Claims;
using frontendnet.Models;
using frontendnet.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;

namespace frontendnet;

[Authorize(Roles = "Administrador")]
public class ProductosController(ProductosClientService productos,
    CategoriasClientService categorias,
    ArchivosClientService archivos,
    IConfiguration configuration) : Controller
{
    public async Task<IActionResult> Index(string? s)
    {
        List<Producto>? lista = [];
        try
        {
            lista = await productos.GetAsync(s);
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
        if (User.FindFirstValue(ClaimTypes.Role) == "Administrador")
            ViewBag.SoloAdmin = true;

        ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
        ViewBag.search = s;
        return View(lista);
    }
    public async Task<IActionResult> Detalle(int id)
{
    Producto? item = null;
    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    try
    {
        item = await productos.GetAsync(id);
        if (item == null) return NotFound();
    }
    catch (HttpRequestException ex)
    {
        if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
            return RedirectToAction("Salir", "Auth");
    }
    return View(item);
}

public async Task<IActionResult> Crear()
{
    await ProductosDropDownListAsync();
    return View();
}

[HttpPost]
[ValidateAntiForgeryToken]
public async Task<IActionResult> CrearAsync(Producto itemToCreate)
{
    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    if (ModelState.IsValid)
    {
        try
        {
            await productos.PostAsync(itemToCreate);
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
    }

    await ProductosDropDownListAsync();
    ModelState.AddModelError("Nombre", "No ha sido posible realizar la acción. Inténtelo nuevamente.");
    return View(itemToCreate);
}

public async Task<IActionResult> EditarAsync(int id)
{
    Producto? itemToEdit = null;
    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    try
    {
        itemToEdit = await productos.GetAsync(id);
        if (itemToEdit == null) return NotFound();
    }
    catch (HttpRequestException ex)
    {
        if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
            return RedirectToAction("Salir", "Auth");
    }
    await ProductosDropDownListAsync();
    return View(itemToEdit);
}

[HttpPost]
[ValidateAntiForgeryToken]
public async Task<IActionResult> EditarAsync(int id, Producto itemToEdit)
{
    if (id != itemToEdit.ProductoId) return NotFound();

    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    if (ModelState.IsValid)
    {
        try
        {
            await productos.PutAsync(itemToEdit);
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
    }
    await ProductosDropDownListAsync();
    ModelState.AddModelError("Nombre", "No ha sido posible realizar la acción. Inténtelo nuevamente.");
    return View(itemToEdit);
}

public async Task<IActionResult> Eliminar(int id, bool? showError = false)
{
    Producto? itemToDelete = null;
    try
    {
        itemToDelete = await productos.GetAsync(id);
        if (itemToDelete == null) return NotFound();

        if (showError.GetValueOrDefault())
            ViewData["ErrorMessage"] = "No ha sido posible realizar la acción. Inténtelo nuevamente.";
    }
    catch (HttpRequestException ex)
    {
        if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
            return RedirectToAction("Salir", "Auth");
    }
    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    return View(itemToDelete);
}

[HttpPost]
[ValidateAntiForgeryToken]
public async Task<IActionResult> Eliminar(int id)
{
    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    if (ModelState.IsValid)
    {
        try
        {
            await productos.DeleteAsync(id);
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
    }
    // En caso de error
    return RedirectToAction(nameof(Eliminar), new { id, showError = true });
}

[AcceptVerbs("GET", "POST")]
public IActionResult ValidaPoster(string Poster)
{
    if (Uri.IsWellFormedUriString(Poster, UriKind.Absolute) || Poster.Equals("N/A"))
        return Json(true);
    return Json(false);
}

public async Task<IActionResult> Categorias(int id)
{
    Producto? itemToView = null;
    try
    {
        itemToView = await productos.GetAsync(id);
        if (itemToView == null) return NotFound();
    }
    catch (HttpRequestException ex)
    {
        if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
            return RedirectToAction("Salir", "Auth");
    }
    ViewData["ProductoId"] = itemToView?.ProductoId;
    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    return View(itemToView);
}
public async Task<IActionResult> CategoriasRemover(int id, int categoriaid, bool? showError = false)
{
    ProductoCategoria? itemToView = null;
    try
    {
        Producto? producto = await productos.GetAsync(id);
        if (producto == null) return NotFound();

        Categoria? categoria = await categorias.GetAsync(categoriaid);
        if (categoria == null) return NotFound();

        itemToView = new ProductoCategoria { Producto = producto, CategoriaId = categoriaid, Nombre = categoria.Nombre };

        if (showError.GetValueOrDefault())
            ViewData["ErrorMessage"] = "No ha sido posible realizar la acción. Inténtelo nuevamente.";
    }
    catch (HttpRequestException ex)
    {
        if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
            return RedirectToAction("Salir", "Auth");
    }
    ViewBag.Url = configuration["PUBLIC_URL_WEB_API"] ?? configuration["PublicUrlWebAPI"] ?? configuration["UrlWebAPI"];
    return View(itemToView);
}

[HttpPost]
[ValidateAntiForgeryToken]
public async Task<IActionResult> CategoriasRemover(int id, int categoriaid)
{
    if (ModelState.IsValid)
    {
        try
        {
            await productos.DeleteAsync(id, categoriaid);
            return RedirectToAction(nameof(Categorias), new { id });
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
    }
    // En caso de error
    return RedirectToAction(nameof(CategoriasRemover), new { id, categoriaid, showError = true });
}

private async Task CategoriasDropDownListAsync(object? itemSeleccionado = null)
{
    var listado = await categorias.GetAsync();
    ViewBag.Categoria = new SelectList(listado, "CategoriaId", "Nombre", itemSeleccionado);
}

private async Task ProductosDropDownListAsync(object? itemSeleccionado = null)
{
    var listado = await archivos.GetAsync();
    ViewBag.Archivo = new SelectList(listado, "ArchivoId", "Nombre", itemSeleccionado);
}

}
