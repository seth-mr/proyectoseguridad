using System.Security.Claims;
using frontendnet.Models;
using frontendnet.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;

namespace frontendnet;

[Authorize(Roles = "Administrador")]
public class UsuariosController(UsuariosClientService usuarios, RolesClientService roles) : Controller
{
    public async Task<IActionResult> Index()
    {
        List<Usuario>? lista = [];
        try
        {
            lista = await usuarios.GetAsync();
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
        return View(lista);
    }

    public async Task<IActionResult> Detalle(string id)
{
    Usuario? item = null;
    try
    {
        item = await usuarios.GetAsync(id);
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
    await RolesDropDownListAsync();
    return View();
}

[HttpPost]
public async Task<IActionResult> CrearAsync(RegistroUsuarioAdmin itemToCreate)
{
    if (ModelState.IsValid)
    {
        try
        {
            await usuarios.SolicitaRegistroAsync(itemToCreate);
            TempData["RegistroMessage"] = "Te enviamos un codigo de 5 digitos al correo de la cuenta a crear.";
            return RedirectToAction(nameof(VerificarRegistro), new { email = itemToCreate.Email });
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");

            ModelState.AddModelError("Email", ex.Message);
        }
    }

    itemToCreate.Password = string.Empty;
    itemToCreate.ConfirmPassword = string.Empty;
    await RolesDropDownListAsync();
    return View(itemToCreate);
}

public IActionResult VerificarRegistro(string? email = null)
{
    if (string.IsNullOrWhiteSpace(email))
        return RedirectToAction(nameof(Crear));

    return View(new VerificarRegistro { Email = email, Codigo = string.Empty });
}

[HttpPost]
[ValidateAntiForgeryToken]
public async Task<IActionResult> VerificarRegistroAsync(VerificarRegistro model)
{
    if (ModelState.IsValid)
    {
        try
        {
            await usuarios.VerificaRegistroAsync(model);
            TempData["SuccessMessage"] = "Cuenta creada correctamente.";
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");

            ModelState.AddModelError("Codigo", ex.Message);
        }
    }

    return View(model);
}

[HttpGet("[controller]/[action]/{email}")]
public async Task<IActionResult> EditarAsync(string email)
{
    Usuario? itemToEdit = null;
    try
    {
        itemToEdit = await usuarios.GetAsync(email);
        if (itemToEdit == null) return NotFound();
    }
    catch (HttpRequestException ex)
    {
        if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
            return RedirectToAction("Salir", "Auth");
    }
    ViewBag.PuedeEditar = !(User.Identity?.Name == email);
    await RolesDropDownListAsync(itemToEdit?.Rol);
    return View(itemToEdit);
}

[HttpPost("[controller]/[action]/{email}")]
public async Task<IActionResult> EditarAsync(string email, Usuario itemToEdit)
{
    if (email != itemToEdit.Email) return NotFound();

    if (ModelState.IsValid)
    {
        try
        {
            await usuarios.PutAsync(itemToEdit);
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
    }
    ModelState.AddModelError("Nombre", "No ha sido posible realizar la acción. Inténtelo nuevamente.");
    ViewBag.PuedeEditar = !(User.Identity?.Name == email);
    await RolesDropDownListAsync(itemToEdit?.Rol);
    return View(itemToEdit);
}

public async Task<IActionResult> Eliminar(string id, bool? showError = false)
{
    Usuario? itemToDelete = null;
    try
    {
        itemToDelete = await usuarios.GetAsync(id);
        if (itemToDelete == null) return NotFound();

        if (showError.GetValueOrDefault())
            ViewData["ErrorMessage"] = "No ha sido posible realizar la acción. Inténtelo nuevamente.";
    }
    catch (HttpRequestException ex)
    {
        if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
            return RedirectToAction("Salir", "Auth");
    }
    ViewBag.PuedeEditar = !(User.Identity?.Name == id);
    return View(itemToDelete);
}

[HttpPost]
public async Task<IActionResult> Eliminar(string id)
{
    if (ModelState.IsValid)
    {
        try
        {
            await usuarios.DeleteAsync(id);
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            if (ex.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                return RedirectToAction("Salir", "Auth");
        }
    }
    return RedirectToAction(nameof(Eliminar), new { id, showError = true });
}

private async Task RolesDropDownListAsync(object? rolSeleccionado = null)
{
    var listado = await roles.GetAsync();
    ViewBag.Rol = new SelectList(listado, "Nombre", "Nombre", rolSeleccionado);
}

}